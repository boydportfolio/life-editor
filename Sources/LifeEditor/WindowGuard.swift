import SwiftUI
import AppKit

@MainActor final class EditorAppDelegate: NSObject, NSApplicationDelegate {
    weak var store: EditorStore?
    var queue:BatchExportQueue = .shared
    var confirmExportQuit:()->Bool = {
        let alert=NSAlert();alert.messageText="Exports are still running."
        alert.informativeText="Keep exporting, or cancel the unfinished exports and quit after their temporary files are cleaned up."
        alert.addButton(withTitle:"Keep Exporting");alert.addButton(withTitle:"Cancel Exports and Quit")
        return alert.runModal() == .alertSecondButtonReturn
    }
    var terminationReply:(Bool)->Void = {NSApp.reply(toApplicationShouldTerminate:$0)}
    private var shutdownTask:Task<Void,Never>?
    func applicationShouldTerminate(_ sender:NSApplication) -> NSApplication.TerminateReply {
        if shutdownTask != nil{return .terminateLater}
        guard store?.confirmDiscard() != false else{return .terminateCancel}
        guard queue.hasWork || store?.exporting == true || store?.exportingFrame == true else{return .terminateNow}
        guard confirmExportQuit() else{return .terminateCancel}
        store?.stopPlayback()
        store?.terminating=true
        queue.cancelAll();store?.cancelExport();store?.cancelFrameExport()
        shutdownTask=Task{@MainActor in
            await queue.cancelAllAndWait(keepAdmissionClosed:true)
            await store?.cancelExportsAndWait()
            terminationReply(true)
            shutdownTask=nil
        }
        return .terminateLater
    }
}

struct WindowGuard: NSViewRepresentable {
    let store: EditorStore
    func makeNSView(context:Context)->GuardView { GuardView(store:store) }
    func updateNSView(_ view:GuardView,context:Context) {}
    @MainActor final class GuardView:NSView,NSWindowDelegate {
        let store:EditorStore
        // AppKit invokes delegate forwarding on the main thread; NSObject declarations are nonisolated.
        nonisolated(unsafe) weak var previousDelegate: (any NSWindowDelegate)?
        init(store:EditorStore){self.store=store;super.init(frame:.zero)}
        required init?(coder:NSCoder){fatalError("init(coder:) unavailable")}
        override func viewDidMoveToWindow(){
            super.viewDidMoveToWindow()
            if let window,window.delegate !== self {previousDelegate=window.delegate;window.delegate=self}
        }
        func windowShouldClose(_ sender:NSWindow)->Bool {store.confirmDiscard()}
        override func responds(to selector:Selector!) -> Bool {
            if super.responds(to:selector) {return true}
            return previousDelegate?.responds(to:selector) ?? false
        }
        override func forwardingTarget(for selector:Selector!) -> Any? {
            previousDelegate?.responds(to:selector) == true ? previousDelegate : super.forwardingTarget(for:selector)
        }
    }
}
