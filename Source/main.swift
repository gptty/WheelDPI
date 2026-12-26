import Cocoa
import ServiceManagement

final class Controller: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let window = NSWindow(contentRect: NSRect(x:0,y:0,width:420,height:410),
                          styleMask:[.titled,.closable,.miniaturizable], backing:.buffered,defer:false)
    let first = NSPopUpButton()
    let second = NSPopUpButton()
    let status = NSTextField(wrappingLabelWithString:"")
    let action = NSButton()
    var worker: Thread?
    var quitting = false
    var ready = false
    var running = false
    var automatic = false
    var restartPending = false
    var retryTimer: Timer?
    var baseline: Int?

    @objc func wake(_ note: Notification) {
        guard !quitting, running || automatic || SMAppService.mainApp.status == .enabled else { return }
        automatic = true
        retryTimer?.invalidate()
        retryTimer = nil
        if let worker {
            restartPending = true
            display("Reconnecting after wake…",busy:true)
            worker.cancel()
        } else { probe() }
    }

    func retryLater() {
        retryTimer?.invalidate()
        retryTimer = Timer.scheduledTimer(withTimeInterval:5,repeats:false) { [weak self] _ in
            guard let self, self.automatic, self.worker == nil, !self.quitting else { return }
            self.retryTimer = nil
            self.probe()
        }
        action.title = "Cancel reconnect"
        toggle.title = action.title
    }

    let login = NSButton(checkboxWithTitle:"Cycle at login and wake",target:nil,action:nil)
    let tray = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
    let summary = NSMenuItem()
    let toggle = NSMenuItem()
    let defaults = UserDefaults.standard

    @objc func showSettings() {
        refreshLogin()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
    }

    func applicationShouldHandleReopen(_ sender:NSApplication, hasVisibleWindows:Bool) -> Bool {
        showSettings()
        return true
    }

    func applicationDidBecomeActive(_ notification:Notification) { refreshLogin() }

    func refreshLogin() {
        let state = SMAppService.mainApp.status
        login.allowsMixedState = state == .requiresApproval
        login.state = state == .requiresApproval ? .mixed : state == .enabled ? .on : .off
        login.title = state == .requiresApproval ? "Cycle at login and wake (approval required)" : "Cycle at login and wake"
    }

    @objc func changeLogin() {
        let service = SMAppService.mainApp
        defer { refreshLogin() }
        do {
            if service.status == .enabled {
                try service.unregister()
                if retryTimer != nil { clicked() }
                automatic = false
            }
            else if service.status != .requiresApproval { try service.register() }
            if service.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            }
        } catch {
            let alert = NSAlert(error:error)
            alert.messageText = "Couldn’t update the login item"
            alert.beginSheetModal(for:window)
        }
    }

    @objc func selectionChanged() {
        guard let a = first.titleOfSelectedItem, let b = second.titleOfSelectedItem else { return }
        if a != b { defaults.set([a,b],forKey:"dpiPair") }
        display(a == b ? "Choose two different DPI values." : "Saved · \(a) and \(b) DPI")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        summary.isEnabled = false
        menu.addItem(summary)
        toggle.target = self
        toggle.action = #selector(clicked)
        menu.addItem(toggle)
        menu.addItem(withTitle:"Settings…",action:#selector(showSettings),keyEquivalent:",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle:"Quit Wheel DPI",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q").target = NSApp
        tray.menu = menu
        tray.button?.toolTip = "Wheel DPI"
        tray.button?.title = "DPI"
        window.isReleasedWhenClosed = false
        window.title = "Wheel DPI"
        window.delegate = self
        func place(_ view:NSView,_ x:Int,_ y:Int,_ w:Int,_ h:Int) {
            view.frame = NSRect(x:x,y:y + (y >= 111 ? 38 : 0),width:w,height:h)
            window.contentView!.addSubview(view)
        }
        func label(_ text:String,_ x:Int,_ y:Int,_ size:CGFloat,_ weight:NSFont.Weight) {
            let field = NSTextField(labelWithString:text)
            field.font = .systemFont(ofSize:size,weight:weight)
            field.textColor = size < 15 ? .secondaryLabelColor : .labelColor
            place(field,x,y,390-x,Int(size)+9)
        }
        label("Pebble M350s",28,306,25,.bold)
        label("Each wheel step switches DPI. Scrolling stays on.",29,277,14,.regular)
        label("DPI A",29,231,12,.semibold)
        label("DPI B",226,231,12,.semibold)
        for (index,box) in [first,second].enumerated() {
            box.controlSize = .large
            box.target = self
            box.action = #selector(selectionChanged)
            box.addItem(withTitle:"—")
            place(box,25+index*197,188,172,38)
        }
        status.font = .monospacedDigitSystemFont(ofSize:14,weight:.medium)
        place(status,29,111,362,62)
        login.target = self
        login.action = #selector(changeLogin)
        login.toolTip = "Apply DPI A and start cycling when you sign in or wake this Mac."
        place(login,28,111,360,24)
        refreshLogin()
        action.controlSize = .large
        action.bezelStyle = .rounded
        action.target = self
        action.action = #selector(clicked)
        action.keyEquivalent = "\r"
        place(action,22,58,376,44)
        let settings = NSButton(title:"Open Input Monitoring settings",target:self,action:#selector(privacy))
        settings.isBordered = false
        settings.contentTintColor = .linkColor
        place(settings,40,20,340,26)
        let quitMenu = NSMenu()
        let root = NSMenuItem()
        quitMenu.addItem(root)
        root.submenu = NSMenu()
        root.submenu?.addItem(withTitle:"Quit Wheel DPI",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        NSApp.mainMenu = quitMenu
        window.center()
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(wake(_:)),
            name:NSWorkspace.didWakeNotification,object:nil)
        automatic = SMAppService.mainApp.status == .enabled
        if !automatic { showSettings() }
        probe()
    }

    @objc func privacy() {
        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
    }

    func display(_ message:String, busy:Bool = false) {
        status.stringValue = message
        first.isEnabled = ready && !running && !busy
        second.isEnabled = first.isEnabled
        action.title = busy ? "Please wait…" : running ? "Stop and restore DPI" : ready ? "Start cycling" : "Connect again"
        action.isEnabled = !busy && (!ready || running || first.indexOfSelectedItem != second.indexOfSelectedItem)
        toggle.title = action.title
        toggle.isEnabled = action.isEnabled
        summary.title = String(message.prefix(while: { $0 != "\n" }).prefix(60))
        tray.button?.title = running ? "DPI ●" : "DPI"
    }

    func finished(_ message:String, retry:Bool) {
        worker = nil
        running = false
        ready = !retry
        display(message)
        if quitting { NSApp.reply(toApplicationShouldTerminate:true); return }
        if restartPending {
            restartPending = false
            probe()
        } else if automatic {
            if retry { retryLater() }
            else { start(applyA:true) }
        }
    }

    func probe() {
        display("Reading mouse settings…",busy:true)
        let thread = Thread {
            let mouse = Mouse()
            do {
                let values = try mouse.connect()
                let dpi = try mouse.read()
                mouse.close()
                DispatchQueue.main.async {
                    let saved = self.defaults.stringArray(forKey:"dpiPair")?.compactMap { Int($0) } ?? []
                    let valid = saved.count == 2 && saved.allSatisfy(values.contains) && saved[0] != saved[1]
                    for (box,target) in zip([self.first,self.second],valid ? saved : [800,1600]) {
                        box.removeAllItems()
                        box.addItems(withTitles:values.map(String.init))
                        let best = values.min { abs($0-target) < abs($1-target) }!
                        box.selectItem(withTitle:String(best))
                    }
                    if self.first.indexOfSelectedItem == self.second.indexOfSelectedItem {
                        self.first.selectItem(at:0)
                        self.second.selectItem(at:values.count-1)
                    }
                    self.finished("Connected · \(dpi) DPI\nStop or quit to restore your original DPI.",retry:false)
                }
            } catch {
                DispatchQueue.main.async { self.finished(error.localizedDescription,retry:true) }
            }
        }
        worker = thread
        thread.start()
    }

    @objc func clicked() {
        if retryTimer != nil {
            retryTimer?.invalidate()
            retryTimer = nil
            automatic = false
            display("Automatic reconnect paused.")
            return
        }
        if running {
            automatic = false
            display("Restoring original DPI…",busy:true)
            worker?.cancel()
            return
        }
        guard ready else { probe(); return }
        start(applyA:false)
    }

    func start(applyA:Bool) {
        let previous = baseline
        guard let a = Int(first.titleOfSelectedItem ?? ""), let b = Int(second.titleOfSelectedItem ?? ""), a != b else {
            display("Choose two different DPI values.")
            return
        }
        running = true
        display("Starting…")
        let thread = Thread {
            let mouse = Mouse()
            var restore: Int? = previous
            var message = ""
            var failed = false
            do {
                let values = try mouse.connect()
                let current = try mouse.read()
                let original = previous ?? current
                guard values.contains(a), values.contains(b), values.contains(original) else {
                    throw Failure("DPI options changed. Reconnect to refresh them.")
                }
                var cycle = Cycle(a:a,b:b,current:current)
                var removed = false
                mouse.disconnected = { removed = true }
                mouse.wheel = { cycle.wheel($0) }
                if applyA && !Thread.current.isCancelled {
                    restore = original
                    try mouse.write(a)
                    guard try mouse.read() == a else { throw Failure("Could not verify DPI A.") }
                    cycle.current = a
                }
                var count = 0
                func update() {
                    let text = "Active · \(cycle.current) DPI · \(count) steps\nOriginal setting · \(original) DPI"
                    DispatchQueue.main.async {
                        if self.action.isEnabled { self.display(text) }
                    }
                }
                update()
                while !Thread.current.isCancelled {
                    if removed { throw Failure("Mouse disconnected.") }
                    guard let target = cycle.next() else {
                        CFRunLoopRunInMode(.defaultMode,0.04,true)
                        continue
                    }
                    restore = original
                    try mouse.write(target)
                    if count < 2, try mouse.read() != target {
                        throw Failure("Mouse did not apply the requested DPI.")
                    }
                    cycle.current = target
                    count += 1
                    update()
                }
                message = "Stopped · \(original) DPI"
            } catch {
                failed = true
                message = error.localizedDescription
            }
            mouse.wheel = { _ in }
            if let original = restore {
                do {
                    try mouse.write(original)
                    guard try mouse.read() == original else { throw Failure("Restore failed.") }
                    restore = nil
                } catch {
                    message = "Could not confirm restoration to \(original) DPI. Check your mouse settings."
                    failed = true
                }
            }
            mouse.close()
            let result = (message,failed,restore)
            DispatchQueue.main.async {
                self.baseline = result.2
                self.finished(result.0,retry:result.1)
            }
        }
        worker = thread
        thread.start()
    }

    func windowShouldClose(_ sender:NSWindow) -> Bool {
        sender.orderOut(nil)
        return false
    }
    func applicationShouldTerminate(_ sender:NSApplication) -> NSApplication.TerminateReply {
        retryTimer?.invalidate()
        guard let thread = worker else { return .terminateNow }
        quitting = true
        display("Closing…",busy:true)
        thread.cancel()
        return .terminateLater
    }
}

let app = NSApplication.shared
let controller = Controller()
app.setActivationPolicy(.accessory)
app.delegate = controller
app.run()
