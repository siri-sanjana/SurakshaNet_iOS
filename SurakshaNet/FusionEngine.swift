//
//  FusionEngine.swift
//  SurakshaNet
//
//  Risk fusion engine combining all sensor data with weighted analysis
//

import Foundation
import CoreLocation

class FusionEngine {
    
    // MARK: - Properties
    private var weights: [String: Double] = [
        "audio": 0.5,
        "movement": 0.3,
        "context": 0.2
    ]
    
    private let highRiskThreshold = 0.7
    private let criticalRiskThreshold = 0.8
    private let mediumRiskThreshold = 0.4
    
    private var fusionHistory: [FusionResult] = []
    private var currentRiskScore: Double = 0.0
    private var currentThreatLevel: ThreatLevel = .low
    
    // Temporal analysis
    private var riskTrend: [Double] = []
    private let trendWindowSize = 10
    
    // MARK: - Fusion Logic
    func fuseData(_ audioData: AudioData, _ motionData: MotionData, _ locationData: LocationData) -> FusionResult {
        
        // Calculate individual scores
        let audioScore = calculateAudioScore(audioData)
        let movementScore = calculateMovementScore(motionData)
        let contextScore = calculateContextScore(locationData)
        
        // Apply weights
        let weightedAudio = audioScore * weights["audio"]!
        let weightedMovement = movementScore * weights["movement"]!
        let weightedContext = contextScore * weights["context"]!
        
        // Calculate base risk score
        let baseRisk = weightedAudio + weightedMovement + weightedContext
        
        // Apply temporal analysis
        let temporalAdjustment = calculateTemporalAdjustment(baseRisk)
        
        // Apply confidence scoring
        let confidenceScore = calculateConfidenceScore(audioData, motionData, locationData)
        
        // Final risk score
        let finalRisk = (baseRisk + temporalAdjustment) * confidenceScore
        let clampedRisk = max(0.0, min(1.0, finalRisk))
        
        // Determine threat level
        let threatLevel = determineThreatLevel(clampedRisk)
        
        // Create fusion result
        let result = FusionResult(
            timestamp: Date().iso8601Format(),
            audioScore: audioScore,
            movementScore: movementScore,
            contextScore: contextScore,
            totalRisk: clampedRisk,
            threatLevel: threatLevel,
            triggerAlert: shouldTriggerAlert(clampedRisk, threatLevel),
            sensorData: [
                "audio": audioData,
                "movement": motionData,
                "context": locationData
            ],
            confidence: confidenceScore,
            temporalAdjustment: temporalAdjustment
        )
        
        // Update history
        updateFusionHistory(result)
        
        return result
    }
    
    // MARK: - Individual Score Calculations
    private func calculateAudioScore(_ audioData: AudioData) -> Double {
        let fear = audioData.emotionProbabilities["fear"] ?? 0.0
        let panic = audioData.emotionProbabilities["panic"] ?? 0.0
        _ = audioData.emotionProbabilities["angry"] ?? 0.0
        
        // Combine fear and panic for danger score
        let dangerScore = fear + panic
        
        // Apply non-linear scaling for higher sensitivity to distress
        let scaledScore = pow(dangerScore, 0.8) // Slight curve for sensitivity
        
        return min(1.0, scaledScore)
    }
    
    private func calculateMovementScore(_ motionData: MotionData) -> Double {
        var score = motionData.movementScore
        
        // Apply multipliers for specific dangerous patterns
        if motionData.fallDetected {
            score = min(1.0, score + 0.4) // Significant boost for falls
        }
        
        if motionData.shakeDetected {
            score = min(1.0, score + 0.2) // Moderate boost for shaking
        }
        
        if motionData.suddenStopDetected {
            score = min(1.0, score + 0.15) // Small boost for sudden stops
        }
        
        if motionData.fastMovementDetected {
            score = min(1.0, score + 0.1) // Small boost for fast movement
        }
        
        return score
    }
    
    private func calculateContextScore(_ locationData: LocationData) -> Double {
        let locationScore = locationData.locationScore
        let timeScore = locationData.timeScore
        let movementPatternScore = locationData.movementPatternScore
        
        // Weighted combination of context factors
        let weightedScore = (0.4 * locationScore + 0.3 * timeScore + 0.3 * movementPatternScore)
        
        return weightedScore
    }
    
    // MARK: - Temporal Analysis
    private func calculateTemporalAdjustment(_ currentRisk: Double) -> Double {
        // Add current risk to trend
        riskTrend.append(currentRisk)
        
        // Maintain window size
        if riskTrend.count > trendWindowSize {
            riskTrend.removeFirst()
        }
        
        guard riskTrend.count >= 3 else { return 0.0 }
        
        // Calculate trend
        let recentAverage = Array(riskTrend.suffix(3)).reduce(0, +) / 3.0
        let overallAverage = riskTrend.reduce(0, +) / Double(riskTrend.count)
        
        // If recent risk is trending upward, add adjustment
        let trendAdjustment = (recentAverage - overallAverage) * 0.2
        
        return trendAdjustment
    }
    
    // MARK: - Confidence Scoring
    private func calculateConfidenceScore(_ audioData: AudioData, _ motionData: MotionData, _ locationData: LocationData) -> Double {
        var confidenceFactors: [Double] = []
        
        // Audio confidence
        let audioConfidence = calculateAudioConfidence(audioData)
        confidenceFactors.append(audioConfidence)
        
        // Motion confidence
        let motionConfidence = calculateMotionConfidence(motionData)
        confidenceFactors.append(motionConfidence)
        
        // Location confidence
        let locationConfidence = calculateLocationConfidence(locationData)
        confidenceFactors.append(locationConfidence)
        
        // Overall confidence (weighted average)
        let overallConfidence = confidenceFactors.reduce(0, +) / Double(confidenceFactors.count)
        
        return max(0.5, overallConfidence) // Minimum 50% confidence
    }
    
    private func calculateAudioConfidence(_ audioData: AudioData) -> Double {
        // Check if we have valid emotion probabilities
        let hasValidData = audioData.emotionProbabilities.values.allSatisfy { $0 >= 0 && $0 <= 1 }
        return hasValidData ? 0.9 : 0.5
    }
    
    private func calculateMotionConfidence(_ motionData: MotionData) -> Double {
        // Check if motion data is recent and valid
        let hasValidMovementScore = motionData.movementScore >= 0 && motionData.movementScore <= 1
        return hasValidMovementScore ? 0.85 : 0.5
    }
    
    private func calculateLocationConfidence(_ locationData: LocationData) -> Double {
        // Check location accuracy and recency
        let hasValidLocation = locationData.currentLocation.0 != 0 && locationData.currentLocation.1 != 0
        return hasValidLocation ? 0.95 : 0.6
    }
    
    // MARK: - Threat Level Determination
    private func determineThreatLevel(_ riskScore: Double) -> String {
        if riskScore >= criticalRiskThreshold {
            return "CRITICAL"
        } else if riskScore >= highRiskThreshold {
            return "HIGH"
        } else if riskScore >= mediumRiskThreshold {
            return "MEDIUM"
        } else {
            return "LOW"
        }
    }
    
    private func shouldTriggerAlert(_ riskScore: Double, _ threatLevel: String) -> Bool {
        return threatLevel == "HIGH" || threatLevel == "CRITICAL"
    }
    
    // MARK: - History Management
    private func updateFusionHistory(_ result: FusionResult) {
        fusionHistory.append(result)
        currentRiskScore = result.totalRisk
        currentThreatLevel = ThreatLevel(rawValue: result.threatLevel.lowercased()) ?? .low
        
        // Maintain history size
        if fusionHistory.count > 1000 {
            fusionHistory.removeFirst()
        }
    }
    
    // MARK: - Public Methods
    func getCurrentRiskScore() -> Double {
        return currentRiskScore
    }
    
    func getCurrentThreatLevel() -> ThreatLevel {
        return currentThreatLevel
    }
    
    func getFusionHistory() -> [FusionResult] {
        return fusionHistory
    }
    
    func getRiskTrend() -> [Double] {
        return riskTrend
    }
    
    func updateWeights(audio: Double, movement: Double, context: Double) {
        let total = audio + movement + context
        guard total > 0 else { return }
        
        weights["audio"] = audio / total
        weights["movement"] = movement / total
        weights["context"] = context / total
    }
    
    func resetHistory() {
        fusionHistory.removeAll()
        riskTrend.removeAll()
        currentRiskScore = 0.0
        currentThreatLevel = .low
    }
    
    func analyzePattern() -> RiskPattern {
        guard fusionHistory.count >= 5 else {
            return RiskPattern(
                trend: "insufficient_data",
                averageRisk: 0.0,
                riskVolatility: 0.0,
                alertFrequency: 0.0,
                patternConfidence: 0.0
            )
        }
        
        let recentHistory = Array(fusionHistory.suffix(20))
        let riskScores = recentHistory.map { $0.totalRisk }
        
        let averageRisk = riskScores.reduce(0, +) / Double(riskScores.count)
        
        let variance = riskScores.map { pow($0 - averageRisk, 2) }.reduce(0, +) / Double(riskScores.count)
        let volatility = sqrt(variance)
        
        let alertCount = recentHistory.filter { $0.triggerAlert }.count
        let alertFrequency = Double(alertCount) / Double(recentHistory.count)
        
        let trend = calculateRiskTrendDirection(recentHistory)
        
        return RiskPattern(
            trend: trend,
            averageRisk: averageRisk,
            riskVolatility: volatility,
            alertFrequency: alertFrequency,
            patternConfidence: min(1.0, Double(recentHistory.count) / 20.0)
        )
    }
    
    private func calculateRiskTrendDirection(_ history: [FusionResult]) -> String {
        guard history.count >= 3 else { return "insufficient_data" }
        
        let recent = Array(history.suffix(3)).map { $0.totalRisk }
        let older = Array(history.prefix(3)).map { $0.totalRisk }
        
        let recentAverage = recent.reduce(0, +) / Double(recent.count)
        let olderAverage = older.reduce(0, +) / Double(older.count)
        
        let difference = recentAverage - olderAverage
        
        if difference > 0.1 {
            return "increasing"
        } else if difference < -0.1 {
            return "decreasing"
        } else {
            return "stable"
        }
    }
}

extension Date {
    func iso8601Format() -> String {
        ISO8601DateFormatter().string(from: self)
    }
}

// MARK: - Data Models

struct FusionResult {
    let timestamp: String
    let audioScore: Double
    let movementScore: Double
    let contextScore: Double
    let totalRisk: Double
    let threatLevel: String
    let triggerAlert: Bool
    let sensorData: [String: Any]
    let confidence: Double
    let temporalAdjustment: Double
}

struct RiskPattern {
    let trend: String
    let averageRisk: Double
    let riskVolatility: Double
    let alertFrequency: Double
    let patternConfidence: Double
}

enum ThreatLevel: String, CaseIterable, Codable {
    case critical = "CRITICAL"
    case high = "HIGH"
    case medium = "MEDIUM"
    case low = "LOW"
}