import GameController
import SwiftUI
import UIKit

struct WebViewStage: UIViewControllerRepresentable {
    @ObservedObject var store: BrowserStore

    func makeUIViewController(context: Context) -> LBWebStageViewController {
        LBWebStageViewController(store: store)
    }

    func updateUIViewController(_ uiViewController: LBWebStageViewController, context: Context) {
        uiViewController.syncState()
    }
}

final class LBWebStageViewController: GCEventViewController, UIGestureRecognizerDelegate {
    private let store: BrowserStore
    private weak var mountedWebView: LBWebView?
    private var panGesture: UIPanGestureRecognizer?

    private var moveTimer: Timer?
    private var activeDirection: (dx: CGFloat, dy: CGFloat)?
    private var holdSelectTimer: Timer?
    private var didHandleLongSelect = false

    private var isWebInteractionActive: Bool {
        !store.isAnyOverlayPresented
    }

    init(store: BrowserStore) {
        self.store = store
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var canBecomeFirstResponder: Bool {
        isWebInteractionActive
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.03, green: 0.05, blue: 0.10, alpha: 1.0)
        edgesForExtendedLayout = .all
        extendedLayoutIncludesOpaqueBars = true

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.cancelsTouchesInView = false
        pan.delegate = self
        view.addGestureRecognizer(pan)
        panGesture = pan

        syncState()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        mountedWebView?.frame = view.bounds
        let size = view.bounds.size
        Task { @MainActor [weak self] in
            self?.store.updateViewportSize(size)
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        syncState()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopMovementTimer()
        cancelHoldSelect()
    }

    func syncState() {
        let targetView = store.activeTab.webView
        if mountedWebView !== targetView {
            mountedWebView?.removeFromSuperview()
            mountedWebView = targetView
            targetView.frame = view.bounds
            targetView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(targetView)
        }

        let active = isWebInteractionActive
        controllerUserInteractionEnabled = !active
        panGesture?.isEnabled = active

        if active {
            if !isFirstResponder && canBecomeFirstResponder {
                becomeFirstResponder()
            }
        } else {
            stopMovementTimer()
            cancelHoldSelect()
            if isFirstResponder {
                resignFirstResponder()
            }
        }
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === panGesture {
            return isWebInteractionActive
        }
        return true
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        guard isWebInteractionActive else { return }
        let delta = gesture.translation(in: view)
        gesture.setTranslation(.zero, in: view)

        switch store.controlMode {
        case .cursor:
            let gain: CGFloat = 1.25
            store.moveCursor(dx: delta.x * gain, dy: delta.y * gain)
        case .scroll:
            let scrollGain: CGFloat = 2.0
            store.scrollPage(dx: -delta.x * scrollGain, dy: -delta.y * scrollGain)
        }
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard isWebInteractionActive else {
            super.pressesBegan(presses, with: event)
            return
        }

        var handled = false
        for press in presses {
            switch press.type {
            case .upArrow:
                startDirection(dx: 0, dy: -1)
                handled = true
            case .downArrow:
                startDirection(dx: 0, dy: 1)
                handled = true
            case .leftArrow:
                startDirection(dx: -1, dy: 0)
                handled = true
            case .rightArrow:
                startDirection(dx: 1, dy: 0)
                handled = true
            case .select:
                didHandleLongSelect = false
                cancelHoldSelect()
                holdSelectTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        self.didHandleLongSelect = true
                        self.store.toggleControlMode()
                    }
                }
                handled = true
            case .playPause:
                store.showQuickMenu = true
                handled = true
            case .menu:
                if store.activeTab.canGoBack {
                    store.goBack()
                } else {
                    store.goHome()
                }
                handled = true
            default:
                break
            }
        }

        if !handled {
            super.pressesBegan(presses, with: event)
        }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard isWebInteractionActive else {
            super.pressesEnded(presses, with: event)
            return
        }

        var handled = false
        for press in presses {
            switch press.type {
            case .upArrow, .downArrow, .leftArrow, .rightArrow:
                stopMovementTimer()
                handled = true
            case .select:
                cancelHoldSelect()
                if !didHandleLongSelect {
                    if store.controlMode == .cursor {
                        store.clickAtCursor()
                    } else {
                        store.showToast("Hold Select for Cursor Mode")
                    }
                }
                didHandleLongSelect = false
                handled = true
            case .playPause, .menu:
                handled = true
            default:
                break
            }
        }

        if !handled {
            super.pressesEnded(presses, with: event)
        }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        stopMovementTimer()
        cancelHoldSelect()
        super.pressesCancelled(presses, with: event)
    }

    private func startDirection(dx: CGFloat, dy: CGFloat) {
        activeDirection = (dx, dy)
        stepDirection()
        if moveTimer == nil {
            moveTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.stepDirection()
                }
            }
        }
    }

    @MainActor
    private func stepDirection() {
        guard isWebInteractionActive, let dir = activeDirection else {
            stopMovementTimer()
            return
        }
        switch store.controlMode {
        case .cursor:
            store.moveCursor(dx: dir.dx * 15, dy: dir.dy * 15)
        case .scroll:
            store.scrollPage(dx: dir.dx * 26, dy: dir.dy * 26)
        }
    }

    private func stopMovementTimer() {
        moveTimer?.invalidate()
        moveTimer = nil
        activeDirection = nil
    }

    private func cancelHoldSelect() {
        holdSelectTimer?.invalidate()
        holdSelectTimer = nil
    }
}
