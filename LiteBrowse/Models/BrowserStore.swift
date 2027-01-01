import Foundation
import Combine
import QuartzCore
import UIKit

@MainActor
final class BrowserTab: Identifiable, ObservableObject {
    let id = UUID()
    let webView: LBWebView

    @Published var title: String = "Start Page"
    @Published var urlString: String = ""
    @Published var isLoading: Bool = false
    @Published var progress: Double = 0.0
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false
    @Published var errorMessage: String?
    @Published var isBlankStartPage: Bool = true

    var onOpenNewWindow: ((URL) -> Void)?
    var onStateUpdated: (() -> Void)?

    var hostDisplay: String {
        guard !isBlankStartPage, let host = URL(string: urlString)?.host else { return "New Tab" }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    init(userAgent: String, zoom: CGFloat) {
        let view = LBWebView(frame: CGRect(x: 0, y: 0, width: 1920, height: 1080))
        view.customUserAgent = userAgent
        view.pageZoom = zoom
        self.webView = view
        bindCallbacks()
    }

    private func bindCallbacks() {
        webView.onStateChange = { [weak self] in
            self?.syncFromWebView()
        }
        webView.onLoadError = { [weak self] message in
            guard let self else { return }
            self.errorMessage = message
            self.isLoading = false
            self.onStateUpdated?()
        }
        webView.onOpenNewWindow = { [weak self] url in
            self?.onOpenNewWindow?(url)
        }
        webView.onProcessTerminated = { [weak self] in
            guard let self, !self.isBlankStartPage else { return }
            self.webView.reload()
        }
    }

    func syncFromWebView() {
        if let url = webView.currentURL {
            urlString = url.absoluteString
            if url.absoluteString != "about:blank" {
                isBlankStartPage = false
            }
        }
        if let pageTitle = webView.pageTitle?.trimmingCharacters(in: .whitespacesAndNewlines),
           !pageTitle.isEmpty {
            title = pageTitle
        } else if !isBlankStartPage {
            title = hostDisplay
        }
        isLoading = webView.isLoading
        progress = webView.estimatedProgress
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
        if isLoading {
            errorMessage = nil
        }
        onStateUpdated?()
    }

    func load(_ url: URL) {
        isBlankStartPage = false
        errorMessage = nil
        urlString = url.absoluteString
        title = url.host ?? url.absoluteString
        isLoading = true
        webView.load(url)
        onStateUpdated?()
    }

    func teardown() {
        webView.onStateChange = nil
        webView.onLoadError = nil
        webView.onOpenNewWindow = nil
        webView.onProcessTerminated = nil
        webView.teardown()
    }
}

@MainActor
final class BrowserStore: ObservableObject {
    private enum Keys {
        static let bookmarks = "litebrowse.bookmarks.v1"
        static let userAgent = "litebrowse.userAgent.v1"
        static let zoom = "litebrowse.zoom.v1"
    }

    @Published var tabs: [BrowserTab] = []
    @Published var activeTabID: UUID
    @Published var bookmarks: [Bookmark] = []
    @Published var userAgentMode: UserAgentMode = .desktop
    @Published var zoomScale: CGFloat = 1.0
    @Published var controlMode: ControlMode = .cursor

    // Cursor & viewport state
    @Published var cursorPosition: CGPoint = CGPoint(x: 960, y: 540)
    @Published var viewportSize: CGSize = CGSize(width: 1920, height: 1080)
    @Published var isHoveringClickable: Bool = false

    // UI overlays
    @Published var showStartPage: Bool = true
    @Published var showQuickMenu: Bool = false
    @Published var showTabsSheet: Bool = false
    @Published var showPhoneSender: Bool = false
    @Published var showURLInput: Bool = false
    @Published var activeTextInput: WebTextInputRequest?
    @Published var hudToast: String?
    @Published var showHintBadge: Bool = true

    private var toastTask: Task<Void, Never>?
    private var hintTask: Task<Void, Never>?
    private var lastHoverCheckTime: CFTimeInterval = 0
    private var hoverCheckInFlight = false
    private var tabObservation: AnyCancellable?

    var activeTab: BrowserTab {
        if let found = tabs.first(where: { $0.id == activeTabID }) {
            return found
        }
        return tabs[0]
    }

    var isWebAvailable: Bool {
        activeTab.webView.isAvailable
    }

    var isAnyOverlayPresented: Bool {
        showStartPage || showQuickMenu || showTabsSheet || showPhoneSender || showURLInput || activeTextInput != nil
    }

    var isCurrentPageBookmarked: Bool {
        let current = activeTab.urlString
        guard !current.isEmpty, !activeTab.isBlankStartPage else { return false }
        return bookmarks.contains(where: { $0.urlString == current })
    }

    init() {
        let defaults = UserDefaults.standard
        let initialUA: UserAgentMode
        if let uaRaw = defaults.string(forKey: Keys.userAgent),
           let ua = UserAgentMode(rawValue: uaRaw) {
            initialUA = ua
        } else {
            initialUA = .desktop
        }

        let savedZoom = defaults.double(forKey: Keys.zoom)
        let initialZoom: CGFloat = (savedZoom >= 0.5 && savedZoom <= 3.0) ? CGFloat(savedZoom) : 1.0

        let initialBookmarks: [Bookmark]
        if let data = defaults.data(forKey: Keys.bookmarks),
           let decoded = try? JSONDecoder().decode([Bookmark].self, from: data),
           !decoded.isEmpty {
            initialBookmarks = decoded
        } else {
            initialBookmarks = Bookmark.defaults
        }

        let initialTab = BrowserTab(userAgent: initialUA.userAgentString, zoom: initialZoom)
        self.userAgentMode = initialUA
        self.zoomScale = initialZoom
        self.bookmarks = initialBookmarks
        self.tabs = [initialTab]
        self.activeTabID = initialTab.id
        wireTab(initialTab)
        observeActiveTab()
    }

    // MARK: - Navigation

    func open(_ rawInput: String, inNewTab: Bool = false, toast: String? = nil) {
        guard let url = URLNormalizer.normalize(rawInput) else { return }
        if inNewTab {
            let tab = createTab()
            activeTabID = tab.id
            observeActiveTab()
            tab.load(url)
        } else {
            activeTab.load(url)
        }
        dismissAllOverlays()
        if let toast {
            showToast(toast)
        }
        bumpHintBadge()
    }

    func openURL(_ url: URL, inNewTab: Bool = false) {
        open(url.absoluteString, inNewTab: inNewTab)
    }

    func goBack() {
        guard activeTab.canGoBack else { return }
        activeTab.webView.goBack()
    }

    func goForward() {
        guard activeTab.canGoForward else { return }
        activeTab.webView.goForward()
    }

    func reloadOrStop() {
        if activeTab.isLoading {
            activeTab.webView.stopLoading()
        } else if !activeTab.isBlankStartPage {
            activeTab.webView.reload()
        }
    }

    func goHome() {
        showQuickMenu = false
        showTabsSheet = false
        showPhoneSender = false
        showURLInput = false
        activeTextInput = nil
        showStartPage = true
    }

    func dismissAllOverlays() {
        showStartPage = false
        showQuickMenu = false
        showTabsSheet = false
        showPhoneSender = false
        showURLInput = false
        activeTextInput = nil
    }

    // MARK: - Tabs

    @discardableResult
    private func createTab() -> BrowserTab {
        let tab = BrowserTab(userAgent: userAgentMode.userAgentString, zoom: zoomScale)
        wireTab(tab)
        tabs.append(tab)
        return tab
    }

    private func wireTab(_ tab: BrowserTab) {
        tab.onOpenNewWindow = { [weak self] url in
            guard let self else { return }
            self.openURL(url, inNewTab: true)
            self.showToast("Opened in New Tab")
        }
        tab.onStateUpdated = { [weak self] in
            self?.objectWillChange.send()
        }
    }

    private func observeActiveTab() {
        tabObservation = activeTab.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
    }

    func newTab(url: String? = nil) {
        let tab = createTab()
        activeTabID = tab.id
        observeActiveTab()
        if let url, let normalized = URLNormalizer.normalize(url) {
            tab.load(normalized)
            dismissAllOverlays()
        } else {
            showTabsSheet = false
            showQuickMenu = false
            showStartPage = true
        }
        showToast("New Tab")
    }

    func switchToTab(_ id: UUID) {
        guard let tab = tabs.first(where: { $0.id == id }) else { return }
        activeTabID = tab.id
        observeActiveTab()
        showTabsSheet = false
        showQuickMenu = false
        showStartPage = tab.isBlankStartPage
        bumpHintBadge()
    }

    func closeTab(_ id: UUID) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        let removed = tabs.remove(at: idx)
        removed.teardown()

        if tabs.isEmpty {
            let fresh = createTab()
            activeTabID = fresh.id
            observeActiveTab()
            showStartPage = true
            return
        }

        if activeTabID == id {
            let nextIdx = min(idx, tabs.count - 1)
            activeTabID = tabs[nextIdx].id
            observeActiveTab()
            showStartPage = tabs[nextIdx].isBlankStartPage
        }
    }

    // MARK: - Bookmarks

    func toggleBookmarkForCurrentPage() {
        let tab = activeTab
        guard !tab.isBlankStartPage, !tab.urlString.isEmpty else { return }
        if let idx = bookmarks.firstIndex(where: { $0.urlString == tab.urlString }) {
            bookmarks.remove(at: idx)
            saveBookmarks()
            showToast("Bookmark Removed")
        } else {
            addBookmark(title: tab.title, url: tab.urlString)
        }
    }

    func addBookmark(title: String, url: String) {
        guard let normalized = URLNormalizer.normalize(url) else { return }
        let urlStr = normalized.absoluteString
        if bookmarks.contains(where: { $0.urlString == urlStr }) {
            showToast("Already Bookmarked")
            return
        }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = cleanTitle.isEmpty ? (normalized.host ?? urlStr) : cleanTitle
        bookmarks.append(Bookmark(title: finalTitle, urlString: urlStr))
        saveBookmarks()
        showToast("Bookmarked")
    }

    func removeBookmark(_ id: UUID) {
        bookmarks.removeAll(where: { $0.id == id })
        saveBookmarks()
        showToast("Bookmark Removed")
    }

    private func saveBookmarks() {
        if let data = try? JSONEncoder().encode(bookmarks) {
            UserDefaults.standard.set(data, forKey: Keys.bookmarks)
        }
    }

    // MARK: - Settings

    func setUserAgent(_ mode: UserAgentMode) {
        guard userAgentMode != mode else { return }
        userAgentMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: Keys.userAgent)
        for tab in tabs {
            tab.webView.customUserAgent = mode.userAgentString
        }
        if !activeTab.isBlankStartPage {
            activeTab.webView.reload()
        }
        showToast("\(mode.label) Site")
    }

    func setZoom(_ scale: CGFloat) {
        let clamped = max(0.5, min(2.5, scale))
        zoomScale = clamped
        UserDefaults.standard.set(Double(clamped), forKey: Keys.zoom)
        for tab in tabs {
            tab.webView.pageZoom = clamped
        }
        showToast("Zoom \(ZoomLevel.percentageString(clamped))")
    }

    func stepZoom(delta: Int) {
        setZoom(ZoomLevel.stepped(from: zoomScale, delta: delta))
    }

    func clearBrowsingData() {
        activeTab.webView.clearWebsiteData { [weak self] in
            Task { @MainActor in
                self?.showToast("Cache & Cookies Cleared")
            }
        }
    }

    // MARK: - Remote Input & Cursor

    func updateViewportSize(_ size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let wasDefault = (viewportSize == CGSize(width: 1920, height: 1080) && cursorPosition == CGPoint(x: 960, y: 540))
        viewportSize = size
        if wasDefault {
            cursorPosition = CGPoint(x: size.width / 2, y: size.height / 2)
        } else {
            cursorPosition = CGPoint(
                x: max(12, min(size.width - 12, cursorPosition.x)),
                y: max(12, min(size.height - 12, cursorPosition.y))
            )
        }
    }

    func toggleControlMode() {
        controlMode = (controlMode == .cursor) ? .scroll : .cursor
        showToast(controlMode == .cursor ? "Cursor Mode" : "Scroll Mode")
        bumpHintBadge()
    }

    func moveCursor(dx: CGFloat, dy: CGFloat) {
        let margin: CGFloat = 10
        let rawX = cursorPosition.x + dx
        let rawY = cursorPosition.y + dy
        let clampedX = max(margin, min(viewportSize.width - margin, rawX))
        let clampedY = max(margin, min(viewportSize.height - margin, rawY))
        cursorPosition = CGPoint(x: clampedX, y: clampedY)

        // Smooth edge auto-scroll when pushing cursor against top or bottom edge
        let edgeZone: CGFloat = 64
        if clampedY < edgeZone && dy < 0 {
            let speed = max(6, abs(dy) * 1.6)
            activeTab.webView.scrollBy(x: 0, y: -speed)
        } else if clampedY > viewportSize.height - edgeZone && dy > 0 {
            let speed = max(6, abs(dy) * 1.6)
            activeTab.webView.scrollBy(x: 0, y: speed)
        }

        checkHoverStateThrottled()
    }

    func scrollPage(dx: CGFloat, dy: CGFloat) {
        activeTab.webView.scrollBy(x: dx, y: dy)
    }

    private func checkHoverStateThrottled() {
        let now = CACurrentMediaTime()
        guard !hoverCheckInFlight, now - lastHoverCheckTime >= 0.18 else { return }
        lastHoverCheckTime = now
        hoverCheckInFlight = true
        let x = Double(cursorPosition.x)
        let y = Double(cursorPosition.y)
        let js = """
        (function(){
          var el = document.elementFromPoint(\(x), \(y));
          if (!el) return '0';
          var cur = el;
          for (var i = 0; i < 6 && cur; i++) {
            var tag = (cur.tagName || '').toLowerCase();
            if (tag === 'a' || tag === 'button' || tag === 'input' || tag === 'textarea' || tag === 'select' ||
                cur.getAttribute('role') === 'button' || cur.getAttribute('role') === 'link' ||
                cur.getAttribute('contenteditable') === 'true' || cur.onclick) return '1';
            var st = window.getComputedStyle(cur);
            if (st && st.cursor === 'pointer') return '1';
            cur = cur.parentElement;
          }
          return '0';
        })();
        """
        activeTab.webView.evaluateJavaScript(js) { [weak self] result, _ in
            Task { @MainActor in
                guard let self else { return }
                self.hoverCheckInFlight = false
                self.isHoveringClickable = (result == "1")
            }
        }
    }

    func clickAtCursor() {
        let x = Double(cursorPosition.x)
        let y = Double(cursorPosition.y)
        let token = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let js = """
        (function(){
          var old = document.querySelectorAll('[data-lb-input]');
          for (var k = 0; k < old.length; k++) old[k].removeAttribute('data-lb-input');

          var el = document.elementFromPoint(\(x), \(y));
          if (!el) return JSON.stringify({kind:'none'});

          var target = el;
          var inputEl = null;
          var cur = el;
          for (var i = 0; i < 6 && cur; i++) {
            var t = (cur.tagName || '').toLowerCase();
            var type = (cur.getAttribute('type') || '').toLowerCase();
            var editable = (t === 'textarea') ||
                           cur.isContentEditable ||
                           (t === 'input' && ['button','submit','reset','checkbox','radio','file','image','range','color','hidden'].indexOf(type) === -1);
            if (editable && !inputEl) {
              inputEl = cur;
            }
            if (t === 'a' || t === 'button' || t === 'input' || t === 'select' || t === 'textarea' ||
                cur.getAttribute('role') === 'button' || cur.getAttribute('role') === 'link') {
              target = cur;
              break;
            }
            cur = cur.parentElement;
          }

          if (inputEl) {
            inputEl.setAttribute('data-lb-input', '\(token)');
            try { inputEl.focus(); } catch (e) {}
            var tag = (inputEl.tagName || '').toLowerCase();
            var inpType = (inputEl.getAttribute('type') || 'text').toLowerCase();
            var label = inputEl.getAttribute('aria-label') ||
                        inputEl.getAttribute('placeholder') ||
                        inputEl.getAttribute('name') ||
                        (tag === 'textarea' ? 'Text Area' : 'Enter Text');
            return JSON.stringify({
              kind: 'input',
              token: '\(token)',
              value: inputEl.isContentEditable ? (inputEl.innerText || '') : (inputEl.value || ''),
              placeholder: inputEl.getAttribute('placeholder') || '',
              label: label,
              isPassword: inpType === 'password',
              isMultiline: tag === 'textarea' || !!inputEl.isContentEditable
            });
          }

          try { target.focus(); } catch (e) {}
          var opts = {bubbles:true, cancelable:true, view:window, clientX:\(x), clientY:\(y)};
          if (typeof PointerEvent !== 'undefined') {
            el.dispatchEvent(new PointerEvent('pointerdown', opts));
          }
          el.dispatchEvent(new MouseEvent('mousedown', opts));
          if (typeof PointerEvent !== 'undefined') {
            el.dispatchEvent(new PointerEvent('pointerup', opts));
          }
          el.dispatchEvent(new MouseEvent('mouseup', opts));
          el.dispatchEvent(new MouseEvent('click', opts));
          return JSON.stringify({kind:'click'});
        })();
        """

        activeTab.webView.evaluateJavaScript(js) { [weak self] result, _ in
            Task { @MainActor in
                guard let self,
                      let result,
                      let data = result.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let kind = obj["kind"] as? String else { return }

                if kind == "input", let reqToken = obj["token"] as? String {
                    self.activeTextInput = WebTextInputRequest(
                        token: reqToken,
                        label: (obj["label"] as? String) ?? "Enter Text",
                        placeholder: (obj["placeholder"] as? String) ?? "",
                        initialValue: (obj["value"] as? String) ?? "",
                        isPassword: (obj["isPassword"] as? Bool) ?? false,
                        isMultiline: (obj["isMultiline"] as? Bool) ?? false
                    )
                }
            }
        }
    }

    func submitWebTextInput(_ request: WebTextInputRequest, value: String, submitForm: Bool) {
        activeTextInput = nil
        guard let jsonData = try? JSONSerialization.data(withJSONObject: [value]),
              let jsonArray = String(data: jsonData, encoding: .utf8) else { return }

        let submitFlag = submitForm ? "true" : "false"
        let js = """
        (function(){
          var el = document.querySelector('[data-lb-input="\(request.token)"]');
          if (!el) return;
          var val = \(jsonArray)[0];
          try { el.focus(); } catch (e) {}
          var tag = (el.tagName || '').toLowerCase();
          if (el.isContentEditable) {
            el.innerText = val;
          } else if (tag === 'textarea') {
            var taSetter = Object.getOwnPropertyDescriptor(HTMLTextAreaElement.prototype, 'value');
            if (taSetter && taSetter.set) { taSetter.set.call(el, val); } else { el.value = val; }
          } else {
            var inSetter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value');
            if (inSetter && inSetter.set) { inSetter.set.call(el, val); } else { el.value = val; }
          }
          el.dispatchEvent(new Event('input', {bubbles:true}));
          el.dispatchEvent(new Event('change', {bubbles:true}));
          if (\(submitFlag)) {
            var form = el.form || (el.closest ? el.closest('form') : null);
            var enterOpts = {key:'Enter', code:'Enter', keyCode:13, which:13, bubbles:true, cancelable:true};
            el.dispatchEvent(new KeyboardEvent('keydown', enterOpts));
            el.dispatchEvent(new KeyboardEvent('keypress', enterOpts));
            el.dispatchEvent(new KeyboardEvent('keyup', enterOpts));
            if (form) {
              if (typeof form.requestSubmit === 'function') {
                try { form.requestSubmit(); } catch (e) { form.submit(); }
              } else {
                try { form.submit(); } catch (e) {}
              }
            }
          }
          el.removeAttribute('data-lb-input');
        })();
        """
        activeTab.webView.evaluateJavaScript(js, completion: nil)
    }

    func handleRemoteAction(_ action: String) {
        switch action {
        case "back":
            goBack()
        case "forward":
            goForward()
        case "reload":
            reloadOrStop()
        case "toggleMode":
            toggleControlMode()
        case "scrollUp":
            scrollPage(dx: 0, dy: -420)
        case "scrollDown":
            scrollPage(dx: 0, dy: 420)
        case "home":
            goHome()
        case "newTab":
            newTab()
        case "zoomIn":
            stepZoom(delta: 1)
        case "zoomOut":
            stepZoom(delta: -1)
        default:
            break
        }
    }

    // MARK: - HUD & Hints

    func showToast(_ message: String) {
        toastTask?.cancel()
        hudToast = message
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_100_000_000)
            guard !Task.isCancelled else { return }
            self?.hudToast = nil
        }
    }

    func bumpHintBadge() {
        hintTask?.cancel()
        showHintBadge = true
        hintTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_500_000_000)
            guard !Task.isCancelled else { return }
            self?.showHintBadge = false
        }
    }
}
