import AppKit

private struct MenuBarCommand: Decodable {
    let id: String
    let title: String

    static let groups: [[MenuBarCommand]] = {
        guard let url = Bundle.main.url(forResource: "MenuBarItems", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let groups = try? PropertyListDecoder().decode([[MenuBarCommand]].self, from: data) else { return [] }
        return groups
    }()
}

extension Host: NSMenuDelegate {
    var parentBundleIdentifier: String {
        (Bundle.main.bundleIdentifier ?? "com.agentmark.viewer.rapidnotes").replacingOccurrences(of: ".rapidnotes", with: "")
    }

    var parentApplicationURL: URL {
        Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let hidden = Set(parent["AgentMD.hiddenMenuBarCommands"] as? [String] ?? [])
        for group in MenuBarCommand.groups {
            let visible = group.filter { !hidden.contains($0.id) }
            guard !visible.isEmpty else { continue }
            if !menu.items.isEmpty { menu.addItem(.separator()) }
            for command in visible {
                let item = menu.addItem(withTitle: command.title, action: #selector(chooseMenuBarCommand(_:)),
                                        keyEquivalent: command.id == "settings" ? "," : "")
                item.target = self
                item.representedObject = command.id
                if command.id == "edge" { item.state = edgeEnabled ? .on : .off }
            }
        }
        if !menu.items.isEmpty { menu.addItem(.separator()) }
        let quit = NSMenu(title: "Quit")
        quit.autoenablesItems = false
        let quitApp = quit.addItem(withTitle: "Quit Agent MD", action: #selector(quitAgentMD), keyEquivalent: "")
        quitApp.target = self
        quitApp.isEnabled = !NSRunningApplication.runningApplications(withBundleIdentifier: parentBundleIdentifier).isEmpty
        quit.addItem(withTitle: "Quit Rapid Notes", action: #selector(self.quit), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Quit", action: nil, keyEquivalent: "").submenu = quit
    }

    @objc func chooseMenuBarCommand(_ item: NSMenuItem) {
        guard let command = item.representedObject as? String else { return }
        switch command {
        case "rapid": show()
        case "recordings": showRecordings()
        case "edge": edge(item)
        case "edge-access": screenEdgeAccess()
        default: openAgentMD(command)
        }
    }

    private func openAgentMD(_ command: String) {
        guard let url = URL(string: "agent-md://\(command)") else { return }
        if panel.isVisible { hide() }
        let config = NSWorkspace.OpenConfiguration()
        config.addsToRecentItems = false
        NSWorkspace.shared.open([url], withApplicationAt: parentApplicationURL, configuration: config) { [weak self] _, error in
            if let error { DispatchQueue.main.async { self?.desk.report(error) } }
        }
    }

    @objc func quitAgentMD() {
        NSRunningApplication.runningApplications(withBundleIdentifier: parentBundleIdentifier)
            .first { $0.bundleURL?.standardizedFileURL == parentApplicationURL.standardizedFileURL }?.terminate()
    }
}
