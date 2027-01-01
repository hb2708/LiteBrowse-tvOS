import Darwin
import Foundation
import Network

final class PhoneRemoteServer: ObservableObject {
    @Published var isRunning: Bool = false
    @Published var serverURL: String?
    @Published var lastClientEvent: String?
    @Published var statusError: String?
    @Published var keepServerActive: Bool = true

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "io.github.hb2708.litebrowse.remote", qos: .utility)
    private weak var store: BrowserStore?
    private var triedFallbackPort = false

    func attach(store: BrowserStore) {
        self.store = store
    }

    func start(preferredPort: UInt16 = 8765) {
        guard listener == nil else { return }
        statusError = nil
        triedFallbackPort = false
        startListener(port: NWEndpoint.Port(rawValue: preferredPort))
    }

    private func startListener(port: NWEndpoint.Port?) {
        do {
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true
            let newListener: NWListener
            if let port, let preferred = try? NWListener(using: params, on: port) {
                newListener = preferred
            } else {
                newListener = try NWListener(using: params, on: .any)
            }

            newListener.stateUpdateHandler = { [weak self] state in
                Task { @MainActor in
                    guard let self else { return }
                    switch state {
                    case .ready:
                        let activePort = newListener.port?.rawValue ?? 8765
                        let ip = Self.localIPv4Address() ?? "apple-tv.local"
                        self.serverURL = "http://\(ip):\(activePort)"
                        self.isRunning = true
                        self.statusError = nil
                    case .failed(let error):
                        if !self.triedFallbackPort && port != nil {
                            self.triedFallbackPort = true
                            newListener.cancel()
                            self.listener = nil
                            self.startListener(port: nil)
                        } else {
                            self.statusError = error.localizedDescription
                            self.isRunning = false
                            self.serverURL = nil
                            self.listener = nil
                        }
                    case .cancelled:
                        self.isRunning = false
                        self.serverURL = nil
                    default:
                        break
                    }
                }
            }

            newListener.newConnectionHandler = { [weak self] connection in
                self?.handleConnection(connection)
            }

            self.listener = newListener
            newListener.start(queue: queue)
        } catch {
            Task { @MainActor in
                self.statusError = error.localizedDescription
                self.isRunning = false
                self.serverURL = nil
            }
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        Task { @MainActor in
            self.isRunning = false
            self.serverURL = nil
        }
    }

    // MARK: - Connection & Minimal HTTP/1.1 Parser

    private let maxBodyBytes = 64 * 1024
    private let maxHeaderBytes = 16 * 1024

    private func handleConnection(_ connection: NWConnection) {
        connection.start(queue: queue)
        receiveMore(on: connection, buffer: Data())
    }

    private func receiveMore(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else {
                connection.cancel()
                return
            }
            if error != nil {
                connection.cancel()
                return
            }

            var acc = buffer
            if let data { acc.append(data) }

            if acc.count > self.maxHeaderBytes + self.maxBodyBytes {
                self.send(connection: connection, status: "413 Payload Too Large", contentType: "text/plain", body: Data("Too large".utf8))
                return
            }

            if let headerRange = acc.range(of: Data("\r\n\r\n".utf8)) {
                let headerData = acc.subdata(in: 0..<headerRange.lowerBound)
                let bodyStart = headerRange.upperBound
                guard let headerText = String(data: headerData, encoding: .utf8) else {
                    self.send(connection: connection, status: "400 Bad Request", contentType: "text/plain", body: Data("Bad request".utf8))
                    return
                }
                let lines = headerText.components(separatedBy: "\r\n")
                let requestLine = lines.first?.split(separator: " ") ?? []
                let method = requestLine.count >= 1 ? String(requestLine[0]) : "GET"
                let path = requestLine.count >= 2 ? String(requestLine[1]).components(separatedBy: "?").first ?? "/" : "/"

                var contentLength = 0
                for line in lines.dropFirst() {
                    let parts = line.split(separator: ":", maxSplits: 1)
                    if parts.count == 2 && parts[0].trimmingCharacters(in: .whitespaces).lowercased() == "content-length" {
                        contentLength = min(self.maxBodyBytes, max(0, Int(parts[1].trimmingCharacters(in: .whitespaces)) ?? 0))
                    }
                }

                let availableBody = acc.count - bodyStart
                if availableBody >= contentLength || isComplete {
                    let endIdx = min(acc.count, bodyStart + contentLength)
                    let bodyData = acc.subdata(in: bodyStart..<endIdx)
                    self.route(connection: connection, method: method, path: path, body: bodyData)
                    return
                }
            } else if isComplete {
                self.send(connection: connection, status: "400 Bad Request", contentType: "text/plain", body: Data("Incomplete".utf8))
                return
            }

            self.receiveMore(on: connection, buffer: acc)
        }
    }

    private func route(connection: NWConnection, method: String, path: String, body: Data) {
        if method == "GET" && (path == "/" || path == "/index.html") {
            send(connection: connection, status: "200 OK", contentType: "text/html; charset=utf-8", body: Data(Self.remoteHTML.utf8))
            return
        }

        if method == "GET" && path == "/api/state" {
            Task { @MainActor in
                let payload = self.buildStateJSON()
                self.sendJSON(connection: connection, status: "200 OK", object: payload)
            }
            return
        }

        if method == "POST" && path == "/api/open" {
            let json = (try? JSONSerialization.jsonObject(with: body) as? [String: Any]) ?? [:]
            let rawURL = (json["url"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let newTab = (json["newTab"] as? Bool) ?? false
            guard !rawURL.isEmpty else {
                sendJSON(connection: connection, status: "400 Bad Request", object: ["error": "Missing url"])
                return
            }
            Task { @MainActor in
                self.store?.open(rawURL, inNewTab: newTab, toast: "Opened from Phone")
                self.lastClientEvent = "Opened: \(rawURL)"
                self.sendJSON(connection: connection, status: "200 OK", object: self.buildStateJSON())
            }
            return
        }

        if method == "POST" && path == "/api/action" {
            let json = (try? JSONSerialization.jsonObject(with: body) as? [String: Any]) ?? [:]
            let action = (json["action"] as? String) ?? ""
            Task { @MainActor in
                self.store?.handleRemoteAction(action)
                self.lastClientEvent = "Action: \(action)"
                self.sendJSON(connection: connection, status: "200 OK", object: self.buildStateJSON())
            }
            return
        }

        if method == "POST" && path == "/api/bookmark" {
            let json = (try? JSONSerialization.jsonObject(with: body) as? [String: Any]) ?? [:]
            let action = (json["action"] as? String) ?? "add"
            Task { @MainActor in
                guard let store = self.store else {
                    self.sendJSON(connection: connection, status: "503 Service Unavailable", object: ["error": "Unavailable"])
                    return
                }
                if action == "delete", let idStr = json["id"] as? String, let uuid = UUID(uuidString: idStr) {
                    store.removeBookmark(uuid)
                    self.lastClientEvent = "Removed bookmark"
                } else {
                    let url = (json["url"] as? String) ?? store.activeTab.urlString
                    let title = (json["title"] as? String) ?? store.activeTab.title
                    store.addBookmark(title: title, url: url)
                    self.lastClientEvent = "Saved bookmark: \(title)"
                }
                self.sendJSON(connection: connection, status: "200 OK", object: self.buildStateJSON())
            }
            return
        }

        send(connection: connection, status: "404 Not Found", contentType: "text/plain", body: Data("Not Found".utf8))
    }

    @MainActor
    private func buildStateJSON() -> [String: Any] {
        guard let store else {
            return ["title": "", "url": "", "controlMode": "cursor", "tabs": 0, "bookmarks": []]
        }
        let bms: [[String: String]] = store.bookmarks.map {
            ["id": $0.id.uuidString, "title": $0.title, "url": $0.urlString]
        }
        return [
            "title": store.activeTab.title,
            "url": store.activeTab.isBlankStartPage ? "" : store.activeTab.urlString,
            "controlMode": store.controlMode.rawValue,
            "tabs": store.tabs.count,
            "bookmarks": bms,
        ]
    }

    private func sendJSON(connection: NWConnection, status: String, object: Any) {
        let data = (try? JSONSerialization.data(withJSONObject: object)) ?? Data("{}".utf8)
        send(connection: connection, status: status, contentType: "application/json; charset=utf-8", body: data)
    }

    private func send(connection: NWConnection, status: String, contentType: String, body: Data) {
        let header = "HTTP/1.1 \(status)\r\nContent-Type: \(contentType)\r\nContent-Length: \(body.count)\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
        var response = Data(header.utf8)
        response.append(body)
        connection.send(content: response, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    // MARK: - Local IPv4 Discovery

    static func localIPv4Address() -> String? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var fallback: String?
        var ptr: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let current = ptr {
            defer { ptr = current.pointee.ifa_next }
            guard let addr = current.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) else { continue }
            let flags = Int32(current.pointee.ifa_flags)
            guard (flags & IFF_UP) != 0, (flags & IFF_LOOPBACK) == 0 else { continue }

            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else {
                continue
            }
            let ip = String(cString: host)
            if ip.hasPrefix("127.") || ip.hasPrefix("169.254.") { continue }
            let name = String(cString: current.pointee.ifa_name)
            if name == "en0" || name == "en1" {
                return ip
            }
            if fallback == nil {
                fallback = ip
            }
        }
        return fallback
    }

    // MARK: - Embedded Mobile Web Controller (~4 KB)

    private static let remoteHTML = """
    <!doctype html>
    <html lang="en">
    <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
    <title>LiteBrowse Remote</title>
    <style>
      *{box-sizing:border-box}
      body{margin:0;padding:18px;font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif;background:#070d1a;color:#e8f1ff}
      .wrap{max-width:480px;margin:0 auto}
      h1{font-size:20px;margin:0 0 4px;display:flex;align-items:center;gap:8px}
      .sub{font-size:13px;color:#8aa4cc;margin:0 0 18px}
      .card{background:#101b33;border:1px solid #1e335c;border-radius:16px;padding:14px;margin-bottom:14px}
      input[type=text]{width:100%;padding:13px 14px;border-radius:12px;border:1px solid #2b4578;background:#091224;color:#fff;font-size:16px;outline:none}
      input[type=text]:focus{border-color:#38bdf8}
      .row{display:flex;gap:8px;margin-top:10px}
      button{flex:1;padding:12px 10px;border:0;border-radius:12px;font-size:15px;font-weight:600;cursor:pointer;background:#1b2d52;color:#e8f1ff;-webkit-tap-highlight-color:transparent}
      button:active{transform:scale(.97);opacity:.9}
      .primary{background:#0ea5e9;color:#041221}
      .grid{display:grid;grid-template-columns:repeat(3,1fr);gap:8px}
      .now{font-size:13px;color:#9cc2f5;word-break:break-all;margin-top:4px}
      .title{font-size:15px;font-weight:600}
      .bm{display:flex;align-items:center;justify-content:space-between;gap:8px;padding:10px 0;border-top:1px solid #1a2c4f}
      .bm:first-child{border-top:0;padding-top:2px}
      .bm-link{flex:1;min-width:0;cursor:pointer}
      .bm-title{font-size:15px;font-weight:600;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
      .bm-url{font-size:12px;color:#7f9bc4;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
      .del{flex:0 0 auto;padding:6px 10px;font-size:13px;background:#261a2a;color:#ff8fa3}
      #toast{position:fixed;bottom:20px;left:50%;transform:translateX(-50%);background:#0ea5e9;color:#041221;font-weight:700;padding:8px 16px;border-radius:99px;font-size:13px;opacity:0;transition:opacity .2s;pointer-events:none}
      #toast.show{opacity:1}
    </style>
    </head>
    <body>
    <div class="wrap">
      <h1>LiteBrowse Remote</h1>
      <p class="sub">Send links &amp; control your Apple TV</p>
      <div class="card">
        <form id="f">
          <input id="u" type="text" placeholder="Paste URL or search Google..." autocomplete="off" autocapitalize="none" autocorrect="off">
          <div class="row">
            <button class="primary" type="submit">Open on TV</button>
            <button type="button" onclick="openUrl(true)">New Tab</button>
          </div>
        </form>
      </div>
      <div class="card">
        <div class="grid">
          <button onclick="act('back')">&#9664; Back</button>
          <button onclick="act('reload')">&#8635; Reload</button>
          <button onclick="act('forward')">Fwd &#9654;</button>
          <button onclick="act('scrollUp')">&#8593; Scroll</button>
          <button onclick="act('toggleMode')" id="modeBtn">Mode</button>
          <button onclick="act('scrollDown')">&#8595; Scroll</button>
          <button onclick="act('zoomOut')">A&#8722;</button>
          <button onclick="act('home')">Home</button>
          <button onclick="act('zoomIn')">A+</button>
        </div>
      </div>
      <div class="card">
        <div class="title" id="curTitle">Start Page</div>
        <div class="now" id="curUrl">No page loaded</div>
        <div class="row"><button onclick="saveCur()">&#9733; Save Current Page</button></div>
      </div>
      <div class="card" id="bms"></div>
    </div>
    <div id="toast">Sent</div>
    <script>
      const $=id=>document.getElementById(id);
      let state={};
      function toast(t){const el=$('toast');el.textContent=t;el.className='show';clearTimeout(el._t);el._t=setTimeout(()=>el.className='',1500)}
      function render(s){
        state=s||{};
        $('curTitle').textContent=s.title||'Start Page';
        $('curUrl').textContent=s.url||'No page loaded';
        $('modeBtn').textContent=s.controlMode==='scroll'?'Scroll':'Cursor';
        const box=$('bms'); box.innerHTML='';
        (s.bookmarks||[]).forEach(b=>{
          const row=document.createElement('div'); row.className='bm';
          const info=document.createElement('div'); info.className='bm-link';
          info.onclick=()=>send('/api/open',{url:b.url,newTab:false},'Opened');
          const t=document.createElement('div'); t.className='bm-title'; t.textContent=b.title;
          const u=document.createElement('div'); u.className='bm-url'; u.textContent=b.url;
          info.append(t,u);
          const d=document.createElement('button'); d.className='del'; d.textContent='Del';
          d.onclick=()=>send('/api/bookmark',{action:'delete',id:b.id},'Removed');
          row.append(info,d); box.append(row);
        });
      }
      async function load(){try{const r=await fetch('/api/state');render(await r.json())}catch(e){}}
      async function send(p,b,msg){
        try{const r=await fetch(p,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(b)});render(await r.json());if(msg)toast(msg)}
        catch(e){toast('Connection lost')}
      }
      function openUrl(nt){const v=$('u').value.trim();if(!v)return;send('/api/open',{url:v,newTab:nt},nt?'Opened in New Tab':'Sent to TV');$('u').value=''}
      function act(a){send('/api/action',{action:a})}
      function saveCur(){if(!state.url){toast('Open a page first');return}send('/api/bookmark',{action:'add',title:state.title,url:state.url},'Saved')}
      $('f').onsubmit=e=>{e.preventDefault();openUrl(false)};
      load(); setInterval(load,4000);
    </script>
    </body>
    </html>
    """
}
