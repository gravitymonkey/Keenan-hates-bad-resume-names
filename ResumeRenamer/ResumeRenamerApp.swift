// ResumeRenamerApp.swift
// ResumeRenamer
//
// App entry point. Configures a single fixed-size window.

import SwiftUI

@main
struct ResumeRenamerApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .frame(minWidth: 600, minHeight: 500)
        }
        .windowResizability(.contentSize)
    }
}
