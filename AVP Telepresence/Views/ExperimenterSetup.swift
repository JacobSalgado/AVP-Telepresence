//
//  ExperimenterSetup.swift
//  AVP Telepresence
//
//  The script is needs to give each headset a role. The experimenter needs to
//  setup both headset before handing them to particpants
//
//  Created by Research on 12/9/26.
//

import SwiftUI

struct ExperimenterSetup: View {
    @Environment(ControlChannel.self) private var control
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    
    @AppStorage("controlURL") private var urlString = "ws://localhost:8080"
    @AppStorage("controlRole") private var role = "host"
    
    var body: some View {
        NavigationStack {
            Form {
                TextField("Relay URL", text: $urlString)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Picker("Role", selection: $role) {
                    Text("Host").tag("host")
                    Text("Guest").tag("guest")
                }
                .pickerStyle(.segmented)
                
                HStack {
                    Circle()
                        .fill(control.isConnected ? .green : .gray)
                        .frame(width: 10, height: 10)
                    Text(control.isConnected ? "Connected" : "Not Connected")
                    Spacer()
                    Button("Connect") {
                        guard let url = URL(string: urlString) else {return}
                        control.url = url
                        control.role = role
                        appModel.studyRole = (role == "guest") ? .guest : .host
                        control.connect()
                    }
                }
            }
            .navigationTitle("Experimenter Setup")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        
    }
}

#Preview {
    ExperimenterSetup()
        .environment(ControlChannel(url: URL(string: "wss://foam-aus-corps-cal.trycloudflare.com/")!, role: "host"))
        .environment(AppModel())

}
