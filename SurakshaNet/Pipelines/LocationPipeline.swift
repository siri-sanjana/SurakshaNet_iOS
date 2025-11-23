//
//  LocationPipeline.swift
//  SurakshaNet
//
//  GPS context analysis pipeline with offline location intelligence
//

import Foundation
import CoreLocation

class LocationPipeline {
    
    // MARK: - Properties
    private var currentLocation: CLLocation?
    private var previousLocations: [CLLocation] = []
    private var locationHistory: [LocationRecord] = []
    
    // Predefined location categories
    private let homeLocation = CLLocation(latitude: 37.7749, longitude: -122.4194) // San Francisco
    private let frequentLocations: [CLLocation] = [
        CLLocation(latitude: 37.7849, longitude: -122.4094), // Work
        CLLocation(latitude: 37.7649, longitude: -122.4294), // Gym
        CLLocation(latitude: 37.7949, longitude: -122.3994), // Shopping
    ]
    private let isolatedLocations: [CLLocation] = [
        CLLocation(latitude: 37.6549, longitude: -122.5194), // Remote area 1
        CLLocation(latitude: 37.8949, longitude: -122.3194), // Remote area 2
        CLLocation(latitude: 37.5549, longitude: -122.6194), // Remote area 3
    ]
    
    // Dangerous time periods
    private let dangerousTimeRanges: [(start: Int, end: Int)] = [
        (22, 6), // 10 PM to 6 AM
        (0, 5),  // Midnight to 5 AM
    ]
    
    private var currentContextScore: Double = 0.0
    private var isProcessing = false
    
    // MARK: - Location Analysis
    func updateLocation(_ location: CLLocation) {
        currentLocation = location
        
        // Add to history
        locationHistory.append(LocationRecord(
            timestamp: Date(),
            location: location,
            contextScore: 0.0
        ))
        
        // Maintain history size
        if locationHistory.count > 100 {
            locationHistory.removeFirst()
        }
        
        // Update previous locations
        if let current = currentLocation {
            previousLocations.append(current)
            if previousLocations.count > 10 {
                previousLocations.removeFirst()
            }
        }
        
        // Process location context
        if !isProcessing {
            processLocationContext()
        }
    }
    
    private func processLocationContext() {
        isProcessing = true
        
        guard let location = currentLocation else {
            isProcessing = false
            return
        }
        
        // Calculate individual scores
        let locationScore = calculateLocationScore(for: location)
        let timeScore = calculateTimeScore()
        let movementScore = calculateMovementPatternScore()
        
        // Combine scores
        currentContextScore = (0.4 * locationScore + 0.3 * timeScore + 0.3 * movementScore)
        
        // Notify delegate
        DispatchQueue.main.async {
            NotificationCenter.default.post(
                name: .locationContextUpdated,
                object: nil,
                userInfo: [
                    "contextScore": self.currentContextScore,
                    "locationScore": locationScore,
                    "timeScore": timeScore,
                    "movementScore": movementScore,
                    "locationType": self.getLocationType(for: location)
                ]
            )
        }
        
        isProcessing = false
    }
    
    // MARK: - Location Scoring
    private func calculateLocationScore(for location: CLLocation) -> Double {
        // Check if location is isolated
        if isLocationIsolated(location) {
            return 0.8 // High risk for isolated areas
        }
        
        // Check if location is frequent
        if isLocationFrequent(location) {
            return 0.2 // Low risk for frequent locations
        }
        
        // Check if location is home
        if isLocationHome(location) {
            return 0.1 // Very low risk at home
        }
        
        // Unknown location
        return 0.5 // Medium risk for unknown areas
    }
    
    private func calculateTimeScore() -> Double {
        let currentHour = Calendar.current.component(.hour, from: Date())
        
        // Check if current time is in dangerous ranges
        for (start, end) in dangerousTimeRanges {
            if start <= end {
                if currentHour >= start && currentHour < end {
                    return 0.7 // High risk during dangerous hours
                }
            } else {
                // Time range crosses midnight
                if currentHour >= start || currentHour < end {
                    return 0.7 // High risk during dangerous hours
                }
            }
        }
        
        return 0.2 // Low risk during safe hours
    }
    
    private func calculateMovementPatternScore() -> Double {
        guard previousLocations.count >= 2 else {
            return 0.3 // Unknown pattern for new user
        }
        
        // Check for sudden movement to unknown areas
        guard let currentLocation = currentLocation,
              let lastLocation = previousLocations.last else {
            return 0.3
        }
        
        let distance = currentLocation.distance(from: lastLocation) / 1000.0 // Convert to km
        
        if distance > 10 {
            return 0.8 // High risk for sudden long-distance movement
        } else if distance > 5 {
            return 0.5 // Medium risk
        } else {
            return 0.2 // Low risk for normal movement
        }
    }
    
    // MARK: - Location Classification
    private func isLocationHome(_ location: CLLocation) -> Bool {
        let distance = location.distance(from: homeLocation)
        return distance < 100 // Within 100 meters
    }
    
    private func isLocationFrequent(_ location: CLLocation) -> Bool {
        for frequentLocation in frequentLocations {
            let distance = location.distance(from: frequentLocation)
            if distance < 200 { // Within 200 meters
                return true
            }
        }
        return false
    }
    
    private func isLocationIsolated(_ location: CLLocation) -> Bool {
        for isolatedLocation in isolatedLocations {
            let distance = location.distance(from: isolatedLocation)
            if distance < 500 { // Within 500 meters
                return true
            }
        }
        return false
    }
    
    private func getLocationType(for location: CLLocation) -> String {
        if isLocationHome(location) {
            return "home"
        } else if isLocationFrequent(location) {
            return "frequent"
        } else if isLocationIsolated(location) {
            return "isolated"
        } else {
            return "unknown"
        }
    }
    
    // MARK: - Location Intelligence
    func analyzeLocationHistory() -> LocationIntelligence {
        guard locationHistory.count > 5 else {
            return LocationIntelligence(
                familiarityScore: 0.0,
                routineScore: 0.0,
                safetyScore: 0.5
            )
        }
        
        let familiarityScore = calculateFamiliarityScore()
        let routineScore = calculateRoutineScore()
        let safetyScore = calculateSafetyScore()
        
        return LocationIntelligence(
            familiarityScore: familiarityScore,
            routineScore: routineScore,
            safetyScore: safetyScore
        )
    }
    
    private func calculateFamiliarityScore() -> Double {
        // Calculate how familiar the current area is based on visit frequency
        guard let currentLocation = currentLocation else { return 0.0 }
        
        let nearbyVisits = locationHistory.filter { record in
            let distance = currentLocation.distance(from: record.location)
            return distance < 500 // Within 500 meters
        }
        
        let visitCount = Double(nearbyVisits.count)
        let maxVisits = 20.0
        
        return min(visitCount / maxVisits, 1.0)
    }
    
    private func calculateRoutineScore() -> Double {
        // Calculate how routine the current time/location combination is
        let currentTime = Date()
        let currentHour = Calendar.current.component(.hour, from: currentTime)
        let currentDay = Calendar.current.component(.weekday, from: currentTime)
        
        let similarVisits = locationHistory.filter { record in
            let recordHour = Calendar.current.component(.hour, from: record.timestamp)
            let recordDay = Calendar.current.component(.weekday, from: record.timestamp)
            
            // Check if same hour and day of week
            return recordHour == currentHour && recordDay == currentDay
        }
        
        let routineCount = Double(similarVisits.count)
        let maxRoutines = 10.0
        
        return min(routineCount / maxRoutines, 1.0)
    }
    
    private func calculateSafetyScore() -> Double {
        // Calculate safety score based on historical incident rates
        // This is a simplified version - in reality, this would use
        // actual safety data and incident reports
        
        let recentAlerts = locationHistory.filter { record in
            record.contextScore > 0.7 // High context scores indicate potential issues
        }
        
        let incidentRate = Double(recentAlerts.count) / Double(locationHistory.count)
        
        // Lower incident rate = higher safety score
        return max(0.0, 1.0 - incidentRate)
    }
    
    // MARK: - Public Methods
    func getCurrentContextScore() -> Double {
        return currentContextScore
    }
    
    func getLocationHistory() -> [LocationRecord] {
        return locationHistory
    }
    
    func getCurrentLocation() -> CLLocation? {
        return currentLocation
    }
    
    func clearLocationHistory() {
        locationHistory.removeAll()
        previousLocations.removeAll()
        currentContextScore = 0.0
    }
    
    func addSafeLocation(_ location: CLLocation) {
        // Add to frequent locations if not already there
        let isAlreadyFrequent = frequentLocations.contains { frequentLocation in
            location.distance(from: frequentLocation) < 200
        }
        
        if !isAlreadyFrequent {
            // In a real app, this would be saved to user preferences
            print("Added safe location: \(location.coordinate)")
        }
    }
    
    func addDangerousLocation(_ location: CLLocation) {
        // Add to isolated locations if not already there
        let isAlreadyIsolated = isolatedLocations.contains { isolatedLocation in
            location.distance(from: isolatedLocation) < 500
        }
        
        if !isAlreadyIsolated {
            // In a real app, this would be saved to user preferences
            print("Added dangerous location: \(location.coordinate)")
        }
    }
}

// MARK: - Data Models

struct LocationRecord {
    let timestamp: Date
    let location: CLLocation
    let contextScore: Double
}

struct LocationIntelligence {
    let familiarityScore: Double
    let routineScore: Double
    let safetyScore: Double
    
    var overallScore: Double {
        return (familiarityScore + routineScore + safetyScore) / 3.0
    }
}

// MARK: - Notification Names

extension Notification.Name {
    static let locationContextUpdated = Notification.Name("LocationContextUpdated")
}