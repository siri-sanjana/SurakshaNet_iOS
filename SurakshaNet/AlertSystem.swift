//
//  AlertSystem.swift
//  SurakshaNet
//
//  Emergency alert system with SMS, calls, and iOS Shortcuts integration
//

import Foundation
import UIKit
import MessageUI
import CoreLocation
import UserNotifications
import AudioToolbox

class AlertSystem: NSObject {
    private let userId: String
    private let userName: String
    
    // MARK: - Properties
    private var emergencyContacts: [EmergencyContact] = []
    private var alertHistory: [AlertRecord] = []
    private var isAlertActive = false
    
    // Alert thresholds
    private let highRiskThreshold = 0.7
    private let criticalRiskThreshold = 0.8
    
    // MARK: - Initialization
    init(userId: String, userName: String) {
        self.userId = userId
        self.userName = userName
        super.init()
        loadEmergencyContacts()
    }
    
    // MARK: - Emergency Contacts Management
    private func loadEmergencyContacts() {
        // Load contacts from UserDefaults or app settings
        if let savedContacts = UserDefaults.standard.data(forKey: "emergencyContacts_\(userId)") {
            do {
                emergencyContacts = try JSONDecoder().decode([EmergencyContact].self, from: savedContacts)
            } catch {
                print("Failed to load emergency contacts: \(error)")
                setupDefaultContacts()
            }
        } else {
            setupDefaultContacts()
        }
    }
    
    private func setupDefaultContacts() {
        emergencyContacts = [
            EmergencyContact(
                name: "Emergency Contact 1",
                phone: "+1234567890",
                email: "contact1@example.com",
                relationship: "Family"
            ),
            EmergencyContact(
                name: "Emergency Contact 2",
                phone: "+1234567891",
                email: "contact2@example.com",
                relationship: "Friend"
            )
        ]
        
        saveEmergencyContacts()
    }
    
    func saveEmergencyContacts() {
        do {
            let encoded = try JSONEncoder().encode(emergencyContacts)
            UserDefaults.standard.set(encoded, forKey: "emergencyContacts_\(userId)")
        } catch {
            print("Failed to save emergency contacts: \(error)")
        }
    }
    
    func addEmergencyContact(_ contact: EmergencyContact) {
        emergencyContacts.append(contact)
        saveEmergencyContacts()
    }
    
    func removeEmergencyContact(at index: Int) {
        guard index < emergencyContacts.count else { return }
        emergencyContacts.remove(at: index)
        saveEmergencyContacts()
    }

    func updateEmergencyContact(at index: Int, with contact: EmergencyContact) {
        guard emergencyContacts.indices.contains(index) else { return }
        emergencyContacts[index] = contact
        saveEmergencyContacts()
    }

    func getEmergencyContacts() -> [EmergencyContact] {
        return emergencyContacts
    }
    
    // MARK: - Alert Triggering
    func triggerSystemAlert(_ fusionResult: FusionResult) {
        guard !isAlertActive else { return }
        
        let threatLevel = determineThreatLevel(fusionResult.totalRisk)
        
        switch threatLevel {
        case .critical:
            triggerCriticalAlert(fusionResult)
        case .high:
            triggerHighAlert(fusionResult)
        case .medium:
            triggerMediumAlert(fusionResult)
        case .low:
            // No alert needed
            break
        }
    }
    
    private func determineThreatLevel(_ riskScore: Double) -> ThreatLevel {
        if riskScore >= criticalRiskThreshold {
            return .critical
        } else if riskScore >= highRiskThreshold {
            return .high
        } else if riskScore >= 0.4 {
            return .medium
        } else {
            return .low
        }
    }
    
    // MARK: - Alert Types
    private func triggerCriticalAlert(_ fusionResult: FusionResult) {
        isAlertActive = true
        
        let alertMessage = createAlertMessage(fusionResult, level: .critical)
        
        // Immediate actions
        DispatchQueue.main.async {
            self.playAlertSound()
            self.logAlert(fusionResult, message: alertMessage, level: .critical)
            if self.serverWebhookAvailable() {
                self.executeServerEscalation(fusionResult, message: alertMessage)
            } else {
                self.escalateSequentially(alertMessage)
            }
        }
        
        // Auto-reset after 60 seconds
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) {
            self.isAlertActive = false
        }
    }
    
    private func triggerHighAlert(_ fusionResult: FusionResult) {
        isAlertActive = true
        
        let alertMessage = createAlertMessage(fusionResult, level: .high)
        
        DispatchQueue.main.async {
            self.playAlertSound()
            self.prepareForEscalation()
            self.logAlert(fusionResult, message: alertMessage, level: .high)
            if self.serverWebhookAvailable() {
                self.executeServerEscalation(fusionResult, message: alertMessage)
            } else {
                self.escalateSequentially(alertMessage)
            }
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) {
            self.isAlertActive = false
        }
    }
    
    private func triggerMediumAlert(_ fusionResult: FusionResult) {
        // Medium alerts are logged but don't trigger immediate actions
        let alertMessage = createAlertMessage(fusionResult, level: .medium)
        logAlert(fusionResult, message: alertMessage, level: .medium)
    }

    // MARK: - Test Escalation (SMS + Calls)
    func executeFullEscalation(_ fusionResult: FusionResult) {
        let message = createAlertMessage(fusionResult, level: .high)
        if serverWebhookAvailable() {
            executeServerEscalation(fusionResult, message: message)
        } else {
            escalateSequentially(message)
        }
    }

    private func topViewController() -> UIViewController? {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = scene.windows.first,
              let root = window.rootViewController else { return nil }
        var top = root
        while let presented = top.presentedViewController { top = presented }
        return top
    }

    func sendMessageComposeToAllContacts(_ message: String) { triggerSMSShortcutForAllContacts(message) }

    private func callAllContactsSequentially() {
        if let first = emergencyContacts.first {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.makePhoneCall(to: first.phone) }
        }
    }

    private func triggerSMSShortcutForAllContacts(_ message: String) {
        let numbers = emergencyContacts.map { $0.phone }
        let payload: [String: Any] = [
            "numbers": numbers,
            "message": message
        ]
        var successURL: URL? = nil
        if let first = numbers.first {
            let clean = first.replacingOccurrences(of: " ", with: "")
                .replacingOccurrences(of: "-", with: "")
                .replacingOccurrences(of: "(", with: "")
                .replacingOccurrences(of: ")", with: "")
            successURL = URL(string: "tel://\(clean)")
        }
        triggerShortcut(named: smsShortcutName(), inputJSON: payload, successURL: successURL)
    }

    private func triggerCallShortcutForNumbers(_ numbers: [String]) { }

    private func smsShortcutName() -> String {
        if let s = Bundle.main.object(forInfoDictionaryKey: "SMSShortcutName") as? String, !s.isEmpty { return s }
        return "SendEmergency-SMS"
    }
    private func callShortcutName() -> String {
        if let s = Bundle.main.object(forInfoDictionaryKey: "CallShortcutName") as? String, !s.isEmpty { return s }
        return "EmergencyCall"
    }

    private func triggerShortcut(named name: String, inputJSON: [String: Any], successURL: URL? = nil) {
        guard let data = try? JSONSerialization.data(withJSONObject: inputJSON, options: []),
              var json = String(data: data, encoding: .utf8) else { return }
        json = json.replacingOccurrences(of: "\\/", with: "/")
        let encodedInput = json.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? json
        let candidates: [String] = {
            let base = name
            let s1 = name.replacingOccurrences(of: "-", with: " ")
            let s2 = name.replacingOccurrences(of: " ", with: "-")
            return Array(Set([base, s1, s2]))
        }()
        let schemes = ["shortcuts://run-shortcut", "shortcuts://x-callback-url/run-shortcut"]
        for scheme in schemes {
            for candidate in candidates {
                let encodedName = candidate.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? candidate
                var urlString = "\(scheme)?name=\(encodedName)&input=\(encodedInput)"
                if let s = successURL?.absoluteString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
                    urlString += "&x-success=\(s)"
                }
                if let url = URL(string: urlString) {
                    UIApplication.shared.open(url, options: [:]) { _ in }
                }
            }
        }
    }

    // MARK: - Server Escalation (automatic, no UI)
    private func serverWebhookAvailable() -> Bool {
        if let urlString = Bundle.main.object(forInfoDictionaryKey: "AlertWebhookURL") as? String,
           let url = URL(string: urlString), !urlString.isEmpty {
            return UIApplication.shared.canOpenURL(url) || true
        }
        return false
    }
    
    private func executeServerEscalation(_ fusionResult: FusionResult, message: String) {
        guard let urlString = Bundle.main.object(forInfoDictionaryKey: "AlertWebhookURL") as? String,
              let url = URL(string: urlString) else { return }
        
        let payload: [String: Any] = [
            "userId": userId,
            "userName": userName,
            "message": message,
            "contacts": emergencyContacts.map { ["name": $0.name, "phone": $0.phone, "email": $0.email] },
            "timestamp": ISO8601DateFormatter().string(from: Date()),
            "location": formatLocation(fusionResult.sensorData["context"]),
            "risk": fusionResult.totalRisk,
            "threatLevel": determineThreatLevel(fusionResult.totalRisk).rawValue,
            "call": true,
            "sms": true
        ]
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: payload, options: [])
        
        URLSession.shared.dataTask(with: request) { _, _, error in
            if let error = error {
                print("Server escalation failed: \(error)")
            } else {
                print("Server escalation succeeded")
            }
        }.resume()
    }
    
    // MARK: - Alert Message Creation
    private func createAlertMessage(_ fusionResult: FusionResult, level: ThreatLevel) -> String {
        let tf = DateFormatter()
        tf.dateFormat = "h:mma"
        let timeLower = tf.string(from: Date()).lowercased()
        let location = formatLocation(fusionResult.sensorData["context"])
        let percent = Int(fusionResult.totalRisk * 100)
        let mapURL = locationMapURL(fusionResult.sensorData["context"]) 
        
        let rawMessage = "\(userName) is in danger\ndanger level: \(level.rawValue.lowercased()) (\(percent)%)\ncurrent location: \(location)\ntime: \(timeLower)\nmap: \(mapURL)"
        let baseMessage = sanitizeMessage(rawMessage)
        
        switch level {
        case .critical:
            return baseMessage
        case .high:
            return baseMessage
        case .medium:
            return baseMessage
        case .low:
            return baseMessage
        }
    }
    
    private func formatLocation(_ value: Any?) -> String {
        if let ctx = value as? LocationData {
            return String(format: "%.2f, %.2f", ctx.currentLocation.0, ctx.currentLocation.1)
        }
        if let tuple = value as? (Double, Double) {
            return String(format: "%.2f, %.2f", tuple.0, tuple.1)
        }
        return "Unknown"
    }
    
    private func locationMapURL(_ value: Any?) -> String {
        if let ctx = value as? LocationData {
            return String(format: "https://maps.apple.com/?ll=%.6f,%.6f", ctx.currentLocation.0, ctx.currentLocation.1)
        }
        if let tuple = value as? (Double, Double) {
            return String(format: "https://maps.apple.com/?ll=%.6f,%.6f", tuple.0, tuple.1)
        }
        return "https://maps.apple.com/"
    }

    private func sanitizeMessage(_ s: String) -> String {
        var t = s
        t = t.replacingOccurrences(of: "`", with: "")
        t = t.replacingOccurrences(of: "\n\n", with: "\n")
        t = t.replacingOccurrences(of: "  ", with: " ")
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        return t
    }
    
    // MARK: - SMS/MMS Functions
    private func sendSMSToAllContacts(_ message: String) {
        for contact in emergencyContacts {
            sendSMS(to: contact.phone, message: message)
        }
    }
    
    private func sendSMSToPrimaryContacts(_ message: String) {
        // Send to first 2 contacts
        let primaryContacts = Array(emergencyContacts.prefix(2))
        for contact in primaryContacts {
            sendSMS(to: contact.phone, message: message)
        }
    }
    
    private func sendSMS(to phoneNumber: String, message: String) {
        // Method 1: Using iOS Shortcuts (Recommended)
        triggerSMSShortcut(phoneNumber: phoneNumber, message: message)
        
        // Method 2: Using MessageUI (requires user interaction)
        // This would need to be called from a view controller
        
        // Method 3: Email-to-SMS gateway (backup)
        if let email = getEmailForSMS(phoneNumber) {
            sendEmailViaShortcut(email: email, subject: "Emergency Alert", body: message)
        }
    }
    
    // MARK: - iOS Shortcuts Integration
    private func triggerIOSShortcuts() {
        // Create shortcuts for emergency scenarios
        let shortcutURLs = [
            "shortcuts://run-shortcut?name=EmergencyAlert&input=SurakshaNetCritical",
            "shortcuts://run-shortcut?name=SendLocation&input=Emergency",
            "shortcuts://run-shortcut?name=CallEmergency&input=Immediate"
        ]
        
        for urlString in shortcutURLs {
            if let url = URL(string: urlString) {
                UIApplication.shared.open(url, options: [:]) { success in
                    print("Shortcut triggered: \(success)")
                }
            }
        }
    }
    
    private func triggerSMSShortcut(phoneNumber: String, message: String) {
        let payload: [String: Any] = [
            "numbers": [phoneNumber],
            "message": message
        ]
        triggerShortcut(named: smsShortcutName(), inputJSON: payload)
    }
    
    private func sendEmailViaShortcut(email: String, subject: String, body: String) {
        let encodedSubject = subject.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? subject
        let encodedBody = body.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? body
        
        let urlString = "shortcuts://run-shortcut?name=SendEmergencyEmail&input=\(email)|\(encodedSubject)|\(encodedBody)"
        
        if let url = URL(string: urlString) {
            UIApplication.shared.open(url, options: [:]) { success in
                print("Email shortcut triggered: \(success)")
            }
        }
    }
    
    // MARK: - Emergency Call Functions
    private func initiateEmergencyCall() {
        // Method 1: Direct phone call (requires user confirmation)
        if let primaryContact = emergencyContacts.first {
            makePhoneCall(to: primaryContact.phone)
        }
        
        // Method 2: iOS Shortcuts for automatic calling
        triggerCallShortcut()
        
        // Method 3: Prepare call but require user confirmation
        prepareEmergencyCall()
    }
    
    private func makePhoneCall(to phoneNumber: String) {
        let cleanNumber = phoneNumber.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "(", with: "")
            .replacingOccurrences(of: ")", with: "")
        
        if let url = URL(string: "tel://\(cleanNumber)") {
            UIApplication.shared.open(url, options: [:]) { success in
                print("Phone call initiated: \(success)")
            }
        }
    }
    
    private func triggerCallShortcut() {
        let payload: [String: Any] = [ "numbers": emergencyContacts.map { $0.phone } ]
        triggerShortcut(named: callShortcutName(), inputJSON: payload)
    }
    
    private func prepareEmergencyCall() {
        // Create a notification that prompts user to make emergency call
        let content = UNMutableNotificationContent()
        content.title = "Emergency Call Needed"
        content.body = "Tap to call emergency contact"
        content.sound = .default
        
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let request = UNNotificationRequest(identifier: "emergencyCall", content: content, trigger: trigger)
        
        UNUserNotificationCenter.current().add(request)
    }
    
    // MARK: - Alert Sound
    private func playAlertSound() {
        // Play system alert sound
        AudioServicesPlaySystemSound(SystemSoundID(1005)) // SMSReceived_Alert
        
        // Play custom alert sound if available
        if let soundURL = Bundle.main.url(forResource: "emergency_alert", withExtension: "wav") {
            var soundID: SystemSoundID = 0
            AudioServicesCreateSystemSoundID(soundURL as CFURL, &soundID)
            AudioServicesPlaySystemSound(soundID)
        }
    }
    
    // MARK: - Alert Logging
    private func logAlert(_ fusionResult: FusionResult, message: String, level: ThreatLevel) {
        let alertRecord = AlertRecord(
            id: UUID(),
            timestamp: Date(),
            threatLevel: level,
            riskScore: fusionResult.totalRisk,
            location: formatLocation(fusionResult.sensorData["context"]),
            message: message,
            contactsNotified: emergencyContacts.map { $0.phone }
        )
        
        alertHistory.append(alertRecord)
        
        // Keep only last 100 alerts
        if alertHistory.count > 100 {
            alertHistory.removeFirst()
        }
        
        // Save to UserDefaults
        saveAlertHistory()
        
        print("Alert logged: \(level.rawValue) - Risk: \(fusionResult.totalRisk)")
    }
    
    private func saveAlertHistory() {
        do {
            let encoded = try JSONEncoder().encode(alertHistory)
            UserDefaults.standard.set(encoded, forKey: "alertHistory_\(userId)")
        } catch {
            print("Failed to save alert history: \(error)")
        }
    }
    
    func loadAlertHistory() {
        if let savedHistory = UserDefaults.standard.data(forKey: "alertHistory_\(userId)") {
            do {
                alertHistory = try JSONDecoder().decode([AlertRecord].self, from: savedHistory)
            } catch {
                print("Failed to load alert history: \(error)")
            }
        }
    }
    
    // MARK: - Helper Functions
    private func getEmailForSMS(_ phoneNumber: String) -> String? {
        // Common email-to-SMS gateways
        return "+1234567890@txt.att.net"
    }
    
    private func prepareForEscalation() {
        // Prepare system for potential escalation to critical alert
        print("Preparing for potential escalation...")
        
        // Could include:
        // - Pre-loading emergency services
        // - Preparing location data
        // - Setting up backup communication channels
    }
    
    // MARK: - Public Methods
    func getAlertHistory() -> [AlertRecord] {
        return alertHistory
    }
    
    func clearAlertHistory() {
        alertHistory.removeAll()
        saveAlertHistory()
    }
    
    func isCurrentlyAlerting() -> Bool {
        return isAlertActive
    }

    private func escalateSequentially(_ message: String) {
        guard !emergencyContacts.isEmpty else { return }
        escalateNext(message, index: 0)
    }

    private func escalateNext(_ message: String, index: Int) {
        guard index < emergencyContacts.count else { return }
        let contact = emergencyContacts[index]
        let payload: [String: Any] = ["numbers": [contact.phone], "message": message]
        let clean = contact.phone.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "(", with: "")
            .replacingOccurrences(of: ")", with: "")
        let successURL = URL(string: "tel://\(clean)")
        triggerShortcut(named: smsShortcutName(), inputJSON: payload, successURL: successURL)
        DispatchQueue.main.asyncAfter(deadline: .now() + 25) {
            self.escalateNext(message, index: index + 1)
        }
    }
}

extension AlertSystem: MFMessageComposeViewControllerDelegate {
    func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
        controller.dismiss(animated: true)
    }
}

// MARK: - Data Models

struct EmergencyContact: Codable, Identifiable {
    var id: UUID = UUID()
    let name: String
    let phone: String
    let email: String
    let relationship: String
}

// Use ThreatLevel defined in FusionEngine

struct AlertRecord: Codable, Identifiable {
    let id: UUID
    let timestamp: Date
    let threatLevel: ThreatLevel
    let riskScore: Double
    let location: String
    let message: String
    let contactsNotified: [String]
}
