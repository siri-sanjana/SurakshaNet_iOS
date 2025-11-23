//
//  MotionPipeline.swift
//  SurakshaNet
//
//  Movement analysis pipeline with accelerometer and gyroscope processing
//

import Foundation
import CoreMotion

class MotionPipeline {
    
    // MARK: - Properties
    private var accelerometerData: [CMAcceleration] = []
    private var gyroscopeData: [CMRotationRate] = []
    private var motionManager: CMMotionManager?
    
    private let windowSize = 50 // 1 second at 50Hz
    private let samplingRate = 50.0
    
    // Thresholds for anomaly detection
    private let fallThreshold: Double = 3.0 // g
    private let shakeVarianceThreshold: Double = 2.0
    private let suddenStopJerkThreshold: Double = 5.0
    private let fastMovementSpeedThreshold: Double = 5.0 // m/s
    
    private var currentMovementScore: Double = 0.0
    private var isProcessing = false
    
    // MARK: - Initialization
    init() {
        setupMotionManager()
    }
    
    // MARK: - Setup
    private func setupMotionManager() {
        motionManager = CMMotionManager()
        motionManager?.deviceMotionUpdateInterval = 1.0 / samplingRate
        motionManager?.accelerometerUpdateInterval = 1.0 / samplingRate
        motionManager?.gyroUpdateInterval = 1.0 / samplingRate
    }
    
    // MARK: - Motion Data Processing
    func processMotionData(_ motion: CMDeviceMotion) {
        // Add new data to buffers
        accelerometerData.append(motion.userAcceleration)
        gyroscopeData.append(motion.rotationRate)
        
        // Maintain buffer size
        if accelerometerData.count > windowSize {
            accelerometerData.removeFirst()
        }
        if gyroscopeData.count > windowSize {
            gyroscopeData.removeFirst()
        }
        
        // Process when we have enough data
        if accelerometerData.count >= windowSize && !isProcessing {
            processMotionWindow()
        }
    }
    
    private func processMotionWindow() {
        isProcessing = true
        
        // Detect various movement patterns
        let fallDetected = detectFall()
        let shakeDetected = detectShake()
        let suddenStopDetected = detectSuddenStop()
        let fastMovementDetected = detectFastMovement()
        
        // Calculate overall movement score
        let abnormalPatterns = [fallDetected, shakeDetected, suddenStopDetected, fastMovementDetected]
            .map { $0 ? 1.0 : 0.0 }
            .reduce(0, +)
        
        currentMovementScore = abnormalPatterns / 4.0
        
        // Notify delegate
        DispatchQueue.main.async {
            NotificationCenter.default.post(
                name: .movementPatternDetected,
                object: nil,
                userInfo: [
                    "movementScore": self.currentMovementScore,
                    "fallDetected": fallDetected,
                    "shakeDetected": shakeDetected,
                    "suddenStopDetected": suddenStopDetected,
                    "fastMovementDetected": fastMovementDetected
                ]
            )
        }
        
        isProcessing = false
    }
    
    // MARK: - Fall Detection
    private func detectFall() -> Bool {
        guard accelerometerData.count >= windowSize else { return false }
        
        // Calculate acceleration magnitude
        let magnitudes = accelerometerData.map { acc in
            sqrt(acc.x * acc.x + acc.y * acc.y + acc.z * acc.z)
        }
        
        // Look for sudden drop in acceleration (free fall)
        let minMagnitude = magnitudes.min() ?? 0
        
        // Check for free fall followed by impact
        if minMagnitude < fallThreshold {
            // Check if followed by high acceleration (impact)
            let minIndex = magnitudes.firstIndex(of: minMagnitude) ?? 0
            if minIndex < magnitudes.count - 10 {
                let postFallMax = magnitudes[(minIndex + 5)...].max() ?? 0
                return postFallMax > fallThreshold * 2
            }
        }
        
        return false
    }
    
    // MARK: - Shake Detection
    private func detectShake() -> Bool {
        guard accelerometerData.count >= windowSize else { return false }
        
        // Calculate variance in each axis
        let xValues = accelerometerData.map { $0.x }
        let yValues = accelerometerData.map { $0.y }
        let zValues = accelerometerData.map { $0.z }
        
        let xVariance = calculateVariance(xValues)
        let yVariance = calculateVariance(yValues)
        let zVariance = calculateVariance(zValues)
        
        let avgVariance = (xVariance + yVariance + zVariance) / 3.0
        
        return avgVariance > shakeVarianceThreshold
    }
    
    // MARK: - Sudden Stop Detection
    private func detectSuddenStop() -> Bool {
        guard accelerometerData.count >= windowSize else { return false }
        
        // Calculate jerk (derivative of acceleration)
        var jerkMagnitudes: [Double] = []
        
        for i in 1..<accelerometerData.count {
            let prev = accelerometerData[i-1]
            let curr = accelerometerData[i]
            
            let jerkX = curr.x - prev.x
            let jerkY = curr.y - prev.y
            let jerkZ = curr.z - prev.z
            
            let jerkMagnitude = sqrt(jerkX*jerkX + jerkY*jerkY + jerkZ*jerkZ)
            jerkMagnitudes.append(jerkMagnitude)
        }
        
        return jerkMagnitudes.max() ?? 0 > suddenStopJerkThreshold
    }
    
    // MARK: - Fast Movement Detection
    private func detectFastMovement() -> Bool {
        guard accelerometerData.count >= windowSize else { return false }
        
        // Estimate speed by integrating acceleration
        var speed = 0.0
        let dt = 1.0 / samplingRate
        
        for acceleration in accelerometerData {
            let accMagnitude = sqrt(acceleration.x * acceleration.x +
                                  acceleration.y * acceleration.y +
                                  acceleration.z * acceleration.z)
            
            // Simple integration (remove gravity and drift)
            speed += accMagnitude * dt
        }
        
        return abs(speed) > fastMovementSpeedThreshold
    }
    
    // MARK: - Helper Methods
    private func calculateVariance(_ values: [Double]) -> Double {
        guard values.count > 1 else { return 0 }
        
        let mean = values.reduce(0, +) / Double(values.count)
        let squaredDiffs = values.map { ($0 - mean) * ($0 - mean) }
        let variance = squaredDiffs.reduce(0, +) / Double(values.count - 1)
        
        return variance
    }
    
    // MARK: - Public Methods
    func getCurrentMovementScore() -> Double {
        return currentMovementScore
    }
    
    func startMotionUpdates() {
        guard let manager = motionManager else { return }
        
        if manager.isDeviceMotionAvailable {
            manager.startDeviceMotionUpdates(using: .xMagneticNorthZVertical)
            print("Motion updates started")
        }
        
        if manager.isAccelerometerAvailable {
            manager.startAccelerometerUpdates()
        }
        
        if manager.isGyroAvailable {
            manager.startGyroUpdates()
        }
    }
    
    func stopMotionUpdates() {
        motionManager?.stopDeviceMotionUpdates()
        motionManager?.stopAccelerometerUpdates()
        motionManager?.stopGyroUpdates()
        
        // Clear data buffers
        accelerometerData.removeAll()
        gyroscopeData.removeAll()
        currentMovementScore = 0.0
        
        print("Motion updates stopped")
    }
    
    func getMotionData() -> MotionData {
        return MotionData(
            movementScore: currentMovementScore,
            fallDetected: detectFall(),
            shakeDetected: detectShake(),
            suddenStopDetected: detectSuddenStop(),
            fastMovementDetected: detectFastMovement(),
            movementType: "walking"
        )
    }
}

// MARK: - Notification Names

extension Notification.Name {
    static let movementPatternDetected = Notification.Name("MovementPatternDetected")
}