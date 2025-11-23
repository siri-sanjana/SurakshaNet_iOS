//
//  ContentView.swift
//  SurakshaNet
//
//  Main UI for SurakshaNet iOS App
//

import SwiftUI
import CoreLocation
import CoreMotion

struct ContentView: View {
    @StateObject private var viewModel = SurakshaNetViewModel()
    @State private var isMonitoring = false
    @State private var showLogin = false
    @State private var showManageContacts = false
    
    var body: some View {
        NavigationView {
            ScrollView {
            VStack(spacing: 20) {
                // Header
                HeaderView(status: viewModel.systemStatus)
                
                // Risk Score Display
                RiskScoreView(riskScore: viewModel.currentRiskScore, 
                            threatLevel: viewModel.currentThreatLevel)
                
                // Sensor Status
                SensorStatusView(
                    audioStatus: viewModel.audioStatus,
                    motionStatus: viewModel.motionStatus,
                    locationStatus: viewModel.locationStatus
                )
                
                RealTimeDataView(viewModel: viewModel)
                    .frame(height: 220)

                if viewModel.isPreAlertPending {
                    VStack(spacing: 10) {
                        Text("Alert will trigger in \(viewModel.preAlertSecondsRemaining)s")
                            .font(.headline)
                            .foregroundColor(.red)
                        Button("Stop Trigger") {
                            viewModel.cancelPreAlert()
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.red)
                        .foregroundColor(.white)
                        .cornerRadius(12)
                    }
                    .padding()
                    .background(Color.red.opacity(0.1))
                    .cornerRadius(12)
                    .padding(.horizontal)
                }

                
                
                VStack(spacing: 15) {
                    Button(action: {
                        runTestScenario()
                    }) {
                        HStack {
                            Image(systemName: "sos")
                                .font(.title2)
                            Text("Immediate Help (SOS)")
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.orange)
                        .foregroundColor(.white)
                        .cornerRadius(15)
                    }
                }
                .padding(.horizontal)
                
                Button(action: { showManageContacts = true }) {
                    HStack {
                        Image(systemName: "person.3.fill")
                            .font(.title2)
                        Text("Manage Emergency Contacts")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.blue)
                    .foregroundColor(.white)
                    .cornerRadius(15)
                }
                .padding(.horizontal)
                
                NavigationLink(destination: AccountSettingsView(viewModel: viewModel)) {
                    HStack {
                        Image(systemName: "person.crop.circle")
                            .font(.title2)
                        Text("Account Settings")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.purple)
                    .foregroundColor(.white)
                    .cornerRadius(15)
                }
                .padding(.horizontal)
                
                NavigationLink(destination: AlertHistoryView(viewModel: viewModel)) {
                    HStack {
                        Image(systemName: "clock.arrow.circlepath")
                        Text("View Alert History")
                            .fontWeight(.medium)
                        Spacer()
                        Image(systemName: "chevron.right")
                    }
                    .padding()
                    .background(Color.gray.opacity(0.1))
                    .cornerRadius(10)
                }
                .padding(.horizontal)
            }
            .padding(.vertical)
            }
            .scrollIndicators(.hidden)
            .navigationTitle("SurakshaNet")
            .navigationBarTitleDisplayMode(.large)
            .alert("Emergency Alert", isPresented: $viewModel.showAlert) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(viewModel.alertMessage)
            }
            .onAppear {
                if let user = UserSession.shared.currentUser {
                    viewModel.setCurrentUser(user)
                } else {
                    showLogin = true
                }
                viewModel.requestPermissions()
            }
            .sheet(isPresented: $showLogin) {
                LoginView { user in
                    viewModel.setCurrentUser(user)
                    showLogin = false
                }
            }
            .sheet(isPresented: $showManageContacts) {
                ManageContactsView(viewModel: viewModel)
            }
            .onChange(of: viewModel.currentUser) { _, newValue in
                showLogin = (newValue == nil)
            }
        }
    }
    
    private func runTestScenario() {
        viewModel.runTestScenario()
    }
}

// MARK: - Subviews

struct HeaderView: View {
    let status: String
    
    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName: "shield.fill")
                    .font(.largeTitle)
                    .foregroundColor(.blue)
                VStack(alignment: .leading) {
                    Text("SurakshaNet")
                        .font(.title2)
                        .fontWeight(.bold)
                    Text("AI Safety Monitor")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                Spacer()
            }
            
            HStack {
                Circle()
                    .fill(statusColor)
                    .frame(width: 12, height: 12)
                Text(status)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal)
    }
    
    private var statusColor: Color {
        switch status {
        case "Active": return .green
        case "Monitoring": return .blue
        case "Alert": return .red
        default: return .gray
        }
    }
}

struct RiskScoreView: View {
    let riskScore: Double
    let threatLevel: String
    
    var body: some View {
        VStack(spacing: 15) {
            Text("Current Risk Score")
                .font(.headline)
                .foregroundColor(.primary)
            
            ZStack {
                Circle()
                    .stroke(Color.gray.opacity(0.2), lineWidth: 8)
                    .frame(width: 120, height: 120)
                
                Circle()
                    .trim(from: 0, to: CGFloat(riskScore))
                    .stroke(riskColor, lineWidth: 8)
                    .frame(width: 120, height: 120)
                    .rotationEffect(.degrees(-90))
                
                VStack {
                    Text("\(Int(riskScore * 100))%")
                        .font(.title)
                        .fontWeight(.bold)
                        .foregroundColor(riskColor)
                    Text(threatLevel)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            
            if riskScore > 0.7 {
                Label("High Risk Detected!", systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline)
                    .foregroundColor(.red)
            }
        }
        .padding()
        .background(Color.gray.opacity(0.05))
        .cornerRadius(15)
        .padding(.horizontal)
    }
    
    private var riskColor: Color {
        switch riskScore {
        case 0.8...1.0: return .red
        case 0.6..<0.8: return .orange
        case 0.4..<0.6: return .yellow
        default: return .green
        }
    }
}

struct SensorStatusView: View {
    let audioStatus: String
    let motionStatus: String
    let locationStatus: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sensor Status")
                .font(.headline)
                .padding(.horizontal)
            
            HStack(spacing: 20) {
                SensorIndicator(
                    title: "Audio",
                    status: audioStatus,
                    icon: "mic.fill",
                    color: sensorColor(for: audioStatus)
                )
                
                SensorIndicator(
                    title: "Motion",
                    status: motionStatus,
                    icon: "figure.walk",
                    color: sensorColor(for: motionStatus)
                )
                
                SensorIndicator(
                    title: "Location",
                    status: locationStatus,
                    icon: "location.fill",
                    color: sensorColor(for: locationStatus)
                )
            }
            .padding(.horizontal)
        }
        .padding(.vertical, 10)
    }
    
    private func sensorColor(for status: String) -> Color {
        switch status {
        case "Active": return .green
        case "Processing": return .blue
        case "Error": return .red
        default: return .gray
        }
    }
}

struct SensorIndicator: View {
    let title: String
    let status: String
    let icon: String
    let color: Color
    
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(color)
            
            Text(title)
                .font(.caption)
                .fontWeight(.medium)
            
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
        }
        .frame(maxWidth: .infinity)
        .padding(8)
        .background(color.opacity(0.1))
        .cornerRadius(10)
    }
}

struct RealTimeDataView: View {
    @ObservedObject var viewModel: SurakshaNetViewModel
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Real-time Data")
                .font(.headline)
                .padding(.horizontal)
            
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    DataRow(label: "Audio Fear", value: String(format: "%.2f", viewModel.audioFear))
                    DataRow(label: "Audio Panic", value: String(format: "%.2f", viewModel.audioPanic))
                    DataRow(label: "Movement Score", value: String(format: "%.2f", viewModel.movementScore))
                    DataRow(label: "Context Score", value: String(format: "%.2f", viewModel.contextScore))
                    DataRow(label: "Location", value: viewModel.currentLocation)
                    DataRow(label: "Last Update", value: viewModel.lastUpdateTime)
                }
                .padding(.horizontal)
            }
        }
        .padding(.vertical, 10)
        .background(Color.gray.opacity(0.05))
        .cornerRadius(15)
        .padding(.horizontal)
    }
}

struct DataRow: View {
    let label: String
    let value: String
    
    var body: some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.caption.monospacedDigit())
                .fontWeight(.medium)
        }
    }
}

struct AlertHistoryView: View {
    @ObservedObject var viewModel: SurakshaNetViewModel
    
    var body: some View {
        List(viewModel.alertHistory) { alert in
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(alert.threatLevel)
                        .font(.headline)
                        .foregroundColor(threatColor(for: alert.threatLevel))
                    Spacer()
                    Text(alert.timestamp)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Text("Risk: \(alert.riskScore, specifier: "%.2f")")
                    .font(.subheadline)
                
                Text(alert.location)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(.vertical, 8)
        }
        .navigationTitle("Alert History")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Clear") {
                    viewModel.clearAlertHistory()
                }
            }
        }
        .onAppear { viewModel.refreshAlertHistoryFromStore() }
    }
    
    private func threatColor(for level: String) -> Color {
        switch level {
        case "CRITICAL": return .red
        case "HIGH": return .orange
        case "MEDIUM": return .yellow
        default: return .green
        }
    }
}

struct LoginView: View {
    var onComplete: (User) -> Void
    @State private var mode: Int = 0
    @State private var name: String = ""
    @State private var username: String = ""
    @State private var password: String = ""
    @State private var age: String = ""
    @State private var gender: String = "Male"
    @State private var error: String? = nil
    var body: some View {
        NavigationView {
            VStack(spacing: 16) {
                Picker("Mode", selection: $mode) {
                    Text("Login").tag(0)
                    Text("Register").tag(1)
                }
                .pickerStyle(SegmentedPickerStyle())
                .padding(.horizontal)
                if mode == 1 {
                    TextField("Name", text: $name).textFieldStyle(RoundedBorderTextFieldStyle()).padding(.horizontal)
                }
                TextField("Username", text: $username).textFieldStyle(RoundedBorderTextFieldStyle()).padding(.horizontal)
                SecureField("Password", text: $password).textFieldStyle(RoundedBorderTextFieldStyle()).padding(.horizontal)
                if mode == 1 {
                    TextField("Age", text: $age).keyboardType(.numberPad).textFieldStyle(RoundedBorderTextFieldStyle()).padding(.horizontal)
                    Picker("Gender", selection: $gender) {
                        Text("Male").tag("Male")
                        Text("Female").tag("Female")
                        Text("Other").tag("Other")
                    }
                    .pickerStyle(SegmentedPickerStyle())
                    .padding(.horizontal)
                }
                if let err = error { Text(err).foregroundColor(.red).font(.caption) }
                Button(mode == 0 ? "Login" : "Register") {
                    if mode == 0 {
                        guard !username.isEmpty, !password.isEmpty else { error = "Enter username and password"; return }
                        if let user = UserSession.shared.login(username: username, password: password) {
                            onComplete(user)
                        } else { error = "Invalid credentials" }
                    } else {
                        guard !name.isEmpty, !username.isEmpty, !password.isEmpty, let ageInt = Int(age) else { error = "Fill all fields"; return }
                        if let user = UserSession.shared.register(name: name, username: username, password: password, age: ageInt, gender: gender) {
                            onComplete(user)
                        } else { error = "Username already exists" }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.blue)
                .foregroundColor(.white)
                .cornerRadius(12)
                .padding(.horizontal)
                Spacer()
            }
            .navigationTitle("SurakshaNet")
        }
    }
}

struct AccountSettingsView: View {
    @ObservedObject var viewModel: SurakshaNetViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var name: String = ""
    var body: some View {
        Form {
            Section(header: Text("Display Name")) {
                TextField("Name", text: $name)
            }
            Section {
                Button("Save") {
                    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    viewModel.updateCurrentUserName(trimmed)
                    dismiss()
                }
            }
            Section {
                Button("Logout") {
                    viewModel.logout()
                    dismiss()
                }
                .foregroundColor(.red)
            }
        }
        .onAppear { name = viewModel.currentUser?.name ?? "" }
        .navigationTitle("Account Settings")
    }
}

struct ManageContactsView: View {
    @ObservedObject var viewModel: SurakshaNetViewModel
    @State private var name: String = ""
    @State private var phone: String = ""
    @State private var email: String = ""
    @State private var relationship: String = ""
    @State private var editingId: UUID? = nil
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationView {
            VStack {
                List {
                    Section(header: Text("Saved Contacts")) {
                        ForEach(viewModel.emergencyContacts) { contact in
                            VStack(alignment: .leading) {
                                Text(contact.name).font(.headline)
                                Text(contact.phone).font(.caption).foregroundColor(.secondary)
                                if !contact.email.isEmpty { Text(contact.email).font(.caption).foregroundColor(.secondary) }
                                if !contact.relationship.isEmpty { Text(contact.relationship).font(.caption).foregroundColor(.secondary) }
                                HStack {
                                    Button("Edit") {
                                        editingId = contact.id
                                        name = contact.name
                                        phone = contact.phone
                                        email = contact.email
                                        relationship = contact.relationship
                                    }
                                    Spacer()
                                    Button("Delete") {
                                        if let idx = viewModel.emergencyContacts.firstIndex(where: { $0.id == contact.id }) {
                                            viewModel.removeEmergencyContact(at: idx)
                                        }
                                    }.foregroundColor(.red)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    Section(header: Text(editingId == nil ? "Add Contact" : "Edit Contact")) {
                        TextField("Name", text: $name).textFieldStyle(RoundedBorderTextFieldStyle())
                        TextField("Phone", text: $phone).textFieldStyle(RoundedBorderTextFieldStyle())
                        TextField("Email", text: $email).textFieldStyle(RoundedBorderTextFieldStyle())
                        TextField("Relationship", text: $relationship).textFieldStyle(RoundedBorderTextFieldStyle())
                        Button(editingId == nil ? "Add" : "Update") {
                            let newContact = EmergencyContact(id: editingId ?? UUID(), name: name, phone: phone, email: email, relationship: relationship)
                            if let eid = editingId, let idx = viewModel.emergencyContacts.firstIndex(where: { $0.id == eid }) {
                                viewModel.updateEmergencyContact(at: idx, with: newContact)
                            } else {
                                viewModel.addEmergencyContact(newContact)
                            }
                            editingId = nil
                            name = ""; phone = ""; email = ""; relationship = ""
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.green)
                        .foregroundColor(.white)
                        .cornerRadius(12)
                    }
                }
                .listStyle(InsetGroupedListStyle())
                
            }
            .navigationTitle("Emergency Contacts")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Back") { dismiss() }
                }
            }
        }
        .onAppear { viewModel.loadEmergencyContacts() }
    }
}

// MARK: - Preview

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}