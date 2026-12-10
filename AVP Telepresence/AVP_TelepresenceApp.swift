//
//  AVP_TelepresenceApp.swift
//  AVP Telepresence
//
//  Created by Research on 1/27/26.
//

import SwiftUI
import GroupActivities

@main
struct AVP_TelepresenceApp: App {

    @State private var appModel = AppModel()
    @State private var sessionManager = SessionManager()
    @State private var control = ControlChannel(
        url: URL(string: UserDefaults.standard.string(forKey: "controlURL") ?? "ws://localhost:8080")!,
        role: UserDefaults.standard.string(forKey: "controlRole") ?? "host"
    )

    var body: some Scene {
        WindowGroup {
            ContentView()
                .controlCommandRouter() // must come BEFORE .environment
                .environment(appModel)
                .environment(sessionManager)
                .environment(control)
                .background(.black.opacity(0.1))
                .task {
                    appModel.studyRole = (control.role == "guest") ? .guest : .host
                    control.connect()    // connect local dashboard to initialization of app
                }
                .task {
                    // loop catches sessions initiated by either user
                    for await session in CollabActivity.sessions() {
                        sessionManager.appModel = appModel
                        sessionManager.configureSession(session)
                    }
                }
        }
        //.windowStyle(.volumetric)
        //.defaultSize(width: 0.5, height: 0.5, depth: 0.5, in: .meters)
        
        // Instructions Screen
        WindowGroup (id: "Instructions") {
            InstructionsView()
                .environment(appModel)
                
        }
        
        // 360 DEGREE VIDEO
        ImmersiveSpace(id: appModel.immersiveSpaceID) {
            ZStack {
                ImmersiveView()
                TileSudokuView()
            }
            .environment(appModel)
            .environment(sessionManager)
            .environment(control) // each scene needs its own injection
            .onAppear {
                appModel.immersiveSpaceState = .open
                }
                .onDisappear {
                    appModel.immersiveSpaceState = .closed
                }
        }
        .immersionStyle(selection: .constant(.full), in: .full)
    }
}
