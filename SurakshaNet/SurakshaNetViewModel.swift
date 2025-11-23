//
//  SurakshaNetViewModel.swift
//  SurakshaNet
//
//  ViewModel handling all business logic and sensor integration
//

import Foundation
import SwiftUI
import CoreLocation
import CoreMotion
import TensorFlowLite
import AVFoundation
import AVFAudio

@MainActor
class SurakshaNetViewModel: NSObject, ObservableObject {
    // MARK: - Published Properties
    @Published var systemStatus: String = "Inactive"
    @Published var currentRiskScore: Double = 0.0
    @Published var currentThreatLevel: String = "LOW"
    @Published var audioStatus: String = "Inactive"
    @Published var motionStatus: String = "Inactive"
    @Published var locationStatus: String = "Inactive"
    @Published var audioFear: Double = 0.0
    @Published var audioPanic: Double = 0.0
    @Published var movementScore: Double = 0.0
    @Published var contextScore: Double = 0.0
    @Published var currentLocation: String = "Unknown"
    @Published var lastUpdateTime: String = "Never"
    @Published var showAlert: Bool = false
    @Published var alertMessage: String = ""
    @Published var alertHistory: [UIAlertRecord] = []
    @Published var emergencyContacts: [EmergencyContact] = []
    @Published var currentUser: User?
    @Published var isPreAlertPending: Bool = false
    @Published var preAlertSecondsRemaining: Int = 0
    
    // MARK: - Private Properties
    private var audioPipeline: AudioPipeline?
    private var motionPipeline: MotionPipeline?
    private var locationPipeline: LocationPipeline?
    private var fusionEngine: FusionEngine?
    private var alertSystem: AlertSystem?
    
    private var isMonitoring = false
    private var monitoringTimer: Timer?
    private var preAlertTimer: Timer?
    private var motionManager = CMMotionManager()
    private var locationManager = CLLocationManager()
    private var audioEngine = AVAudioEngine()
    
    // MARK: - Initialization
    override init() {
        super.init()
        setupPipelines()
        setupLocationManager()
        if let user = UserSession.shared.currentUser {
            setCurrentUser(user)
        }
        setupObservers()
    }
    
    // MARK: - Setup Methods
    private func setupPipelines() {
        audioPipeline = AudioPipeline()
        motionPipeline = MotionPipeline()
        locationPipeline = LocationPipeline()
        fusionEngine = FusionEngine()
    }
    
    private func setupLocationManager() {
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationManager.requestWhenInUseAuthorization()
    }
    
    private func setupObservers() {
        NotificationCenter.default.addObserver(forName: .audioEmotionDetected, object: nil, queue: .main) { [weak self] note in
            guard let self = self else { return }
            if let emotions = note.userInfo?["emotions"] as? [String: Float] {
                self.audioFear = Double(emotions["fear"] ?? 0)
                self.audioPanic = Double(emotions["panic"] ?? 0)
                self.audioStatus = "Processing"
                self.runMonitoringCycle()
            }
        }
    }
    
    // MARK: - Permission Management
    func requestPermissions() {
        // Request location permission
        locationManager.requestWhenInUseAuthorization()
        
        // Request microphone permission
        if #available(iOS 17.0, *) {
            Task {
                let granted = await AVAudioApplication.requestRecordPermission()
                DispatchQueue.main.async {
                    self.audioStatus = granted ? "Active" : "Permission Denied"
                }
            }
        } else {
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                DispatchQueue.main.async {
                    self.audioStatus = granted ? "Active" : "Permission Denied"
                }
            }
        }
        
        // Request motion permission (iOS handles this automatically)
        if motionManager.isDeviceMotionAvailable {
            motionStatus = "Active"
        } else {
            motionStatus = "Not Available"
        }
    }
    
    // MARK: - Monitoring Control
    func startMonitoring() {
        guard !isMonitoring else { return }
        
        isMonitoring = true
        systemStatus = "Monitoring"
        
        // Start motion updates
        startMotionUpdates()
        
        // Start location updates
        locationManager.startUpdatingLocation()
        locationStatus = "Active"
        
        startAudioMonitoring()
        
        // Start monitoring cycle
        startMonitoringCycle()
        
        print("🚀 SurakshaNet monitoring started")
    }
    
    func stopMonitoring() {
        isMonitoring = false
        systemStatus = "Inactive"
        
        // Stop motion updates
        motionManager.stopDeviceMotionUpdates()
        motionStatus = "Inactive"
        
        // Stop location updates
        locationManager.stopUpdatingLocation()
        locationStatus = "Inactive"
        
        // Stop audio monitoring
        audioEngine.stop()
        audioStatus = "Inactive"
        
        // Stop monitoring timer
        monitoringTimer?.invalidate()
        monitoringTimer = nil
        
        print("🛑 SurakshaNet monitoring stopped")
    }
    
    // MARK: - Motion Updates
    private func startMotionUpdates() {
        guard motionManager.isDeviceMotionAvailable else {
            motionStatus = "Not Available"
            return
        }
        
        motionManager.deviceMotionUpdateInterval = 0.02 // 50Hz
        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, error in
            guard let self = self, let motion = motion else { return }
            
            self.motionPipeline?.processMotionData(motion)
            self.motionStatus = "Processing"
        }
    }
    
    // MARK: - Audio Monitoring
    private func startAudioMonitoring() {
        audioPipeline?.startAudioProcessing()
        audioStatus = "Active"
    }
    
    private func processAudioData() {}
    
    // MARK: - Monitoring Cycle
    private func startMonitoringCycle() {
        monitoringTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { _ in
            self.runMonitoringCycle()
        }
    }
    
    private func runMonitoringCycle() {
        DispatchQueue.global(qos: .background).async { [weak self] in
            guard let self = self else { return }
            // Get sensor data
            let audioData = self.getAudioData()
            let motionData = self.getMotionData()
            let locationData = self.getLocationData()
            
            // Fuse data
            let fusionResult = self.fusionEngine?.fuseData(audioData, motionData, locationData)
            
            // Update UI
            DispatchQueue.main.async {
                self.updateUI(with: fusionResult)
            }
            
            // Check for alerts
            if fusionResult?.triggerAlert == true {
                Task { @MainActor in
                    self.triggerAlert(fusionResult!)
                }
            }
        }
    }
    
    // MARK: - Data Collection
    private func getAudioData() -> AudioData {
        let dangerScore = audioFear + audioPanic
        return AudioData(
            emotionProbabilities: [
                "normal": max(0, 1.0 - dangerScore),
                "fear": audioFear,
                "panic": audioPanic,
                "angry": 0.0
            ],
            dangerScoreAudio: dangerScore
        )
    }
    
    private func getMotionData() -> MotionData {
        let score = motionPipeline?.getCurrentMovementScore() ?? 0.0
        return MotionData(
            movementScore: score,
            fallDetected: score > 0.6,
            shakeDetected: score > 0.4,
            suddenStopDetected: false,
            fastMovementDetected: false,
            movementType: "walking"
        )
    }
    
    private func getLocationData() -> LocationData {
        let score = locationPipeline?.getCurrentContextScore() ?? 0.0
        let location = locationManager.location?.coordinate ?? CLLocationCoordinate2D()
        
        return LocationData(
            currentLocation: (location.latitude, location.longitude),
            locationType: "unknown",
            locationScore: 0.3,
            timeScore: 0.2,
            movementPatternScore: 0.3,
            contextScore: score
        )
    }
    
    // MARK: - UI Updates
    private func updateUI(with result: FusionResult?) {
        guard let result = result else { return }
        
        currentRiskScore = result.totalRisk
        currentThreatLevel = result.threatLevel
        movementScore = result.movementScore
        contextScore = result.contextScore
        lastUpdateTime = Date().formatted(date: .omitted, time: .standard)
        
        if let context = result.sensorData["context"] as? LocationData {
            let location = context.currentLocation
            currentLocation = String(format: "%.4f, %.4f", location.0, location.1)
        }
    }
    
    // MARK: - Alert Handling
    private func triggerAlert(_ result: FusionResult) {
        DispatchQueue.main.async {
            let seconds = 10
            self.alertMessage = "High risk detected. Triggering in \(seconds)s unless stopped."
            self.showAlert = true
            self.isPreAlertPending = true
            self.preAlertSecondsRemaining = seconds
            self.preAlertTimer?.invalidate()
            self.preAlertTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] timer in
                Task { @MainActor in
                    guard let self = self else { return }
                    if self.preAlertSecondsRemaining > 0 {
                        self.preAlertSecondsRemaining -= 1
                    } else {
                        timer.invalidate()
                        if self.isPreAlertPending {
                            self.isPreAlertPending = false
                            self.alertSystem?.triggerSystemAlert(result)
                        }
                    }
                }
            }
            let alertRecord = UIAlertRecord(
                timestamp: Date().formatted(),
                threatLevel: result.threatLevel,
                riskScore: result.totalRisk,
                location: self.currentLocation
            )
            self.alertHistory.append(alertRecord)
        }
    }

    func cancelPreAlert() {
        isPreAlertPending = false
        preAlertTimer?.invalidate()
    }
    
    // MARK: - Test Scenario
    func runTestScenario() {
        print("🧪 Running iOS test scenario...")
        
        // Simulate high-risk conditions
        audioFear = 0.6
        audioPanic = 0.3
        movementScore = 0.8
        contextScore = 0.7
        
        // Force alert
        let testResult = FusionResult(
            timestamp: Date().iso8601Format(),
            audioScore: 0.9,
            movementScore: 0.8,
            contextScore: 0.7,
            totalRisk: 0.85,
            threatLevel: "HIGH",
            triggerAlert: true,
            sensorData: ["context": getLocationData()],
            confidence: 0.9,
            temporalAdjustment: 0.0
        )
        
        updateUI(with: testResult)
        // Immediately escalate for test: send SMS and call sequentially
        alertSystem?.executeFullEscalation(testResult)
        updateUI(with: testResult)
    }

    func loadEmergencyContacts() {
        emergencyContacts = alertSystem?.getEmergencyContacts() ?? []
    }
    func addEmergencyContact(_ contact: EmergencyContact) {
        alertSystem?.addEmergencyContact(contact)
        loadEmergencyContacts()
    }
    func updateEmergencyContact(at index: Int, with contact: EmergencyContact) {
        alertSystem?.updateEmergencyContact(at: index, with: contact)
        loadEmergencyContacts()
    }
    func removeEmergencyContact(at index: Int) {
        alertSystem?.removeEmergencyContact(at: index)
        loadEmergencyContacts()
    }
    func loadAlertHistory() {
        alertSystem?.loadAlertHistory()
        refreshAlertHistoryFromStore()
    }

    func refreshAlertHistoryFromStore() {
        let records = alertSystem?.getAlertHistory() ?? []
        alertHistory = records.map { r in
            UIAlertRecord(
                timestamp: r.timestamp.formatted(date: .numeric, time: .standard),
                threatLevel: r.threatLevel.rawValue,
                riskScore: r.riskScore,
                location: r.location
            )
        }
    }
    
    func clearAlertHistory() {
        alertSystem?.clearAlertHistory()
        alertHistory.removeAll()
    }

    func setCurrentUser(_ user: User) {
        currentUser = user
        alertSystem = AlertSystem(userId: user.id, userName: user.name)
        loadEmergencyContacts()
        loadAlertHistory()
        startMonitoring()
    }

    func logout() {
        stopMonitoring()
        UserSession.shared.logout()
        currentUser = nil
        alertSystem = nil
        emergencyContacts.removeAll()
    }

    func updateCurrentUserName(_ newName: String) {
        guard let user = currentUser else { return }
        if let updated = UsersStore.shared.updateName(for: user.id, newName: newName) {
            UserSession.shared.currentUser = updated
            currentUser = updated
            alertSystem = AlertSystem(userId: updated.id, userName: updated.name)
        }
    }
    
}

// MARK: - CLLocationManagerDelegate

extension SurakshaNetViewModel: CLLocationManagerDelegate {
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        if let location = locations.last {
            locationPipeline?.updateLocation(location)
            currentLocation = String(format: "%.4f, %.4f", location.coordinate.latitude, location.coordinate.longitude)
        }
    }
    
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        locationStatus = "Error: \(error.localizedDescription)"
    }
    
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            locationStatus = "Active"
        case .denied, .restricted:
            locationStatus = "Permission Denied"
        case .notDetermined:
            locationStatus = "Permission Required"
        @unknown default:
            locationStatus = "Unknown"
        }
    }
}

// MARK: - Data Models

struct AudioData {
    let emotionProbabilities: [String: Double]
    let dangerScoreAudio: Double
}

struct MotionData {
    let movementScore: Double
    let fallDetected: Bool
    let shakeDetected: Bool
    let suddenStopDetected: Bool
    let fastMovementDetected: Bool
    let movementType: String
}

struct LocationData {
    let currentLocation: (Double, Double)
    let locationType: String
    let locationScore: Double
    let timeScore: Double
    let movementPatternScore: Double
    let contextScore: Double
}

struct UIAlertRecord: Identifiable {
    let id = UUID()
    let timestamp: String
    let threatLevel: String
    let riskScore: Double
    let location: String
}