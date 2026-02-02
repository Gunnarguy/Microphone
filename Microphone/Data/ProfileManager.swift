//
//  ProfileManager.swift
//  Microphone
//
//  Manages microphone profiles - saving, loading, comparing, and organizing
//

import Foundation
import SwiftUI
import Combine

/// Manages all microphone profiles
@MainActor
class ProfileManager: ObservableObject {
    static let shared = ProfileManager()

    // MARK: - Published Properties
    @Published var profiles: [MicrophoneProfile] = []
    @Published var currentProfile: MicrophoneProfile?
    @Published var isLoading = false

    // MARK: - Storage
    private let profilesKey = "saved_microphone_profiles"
    private let currentProfileKey = "current_profile_id"

    init() {
        loadProfiles()
    }

    // MARK: - Profile Management

    /// Create a new profile
    func createProfile(name: String, deviceModel: String = "", notes: String = "") -> MicrophoneProfile {
        let profile = MicrophoneProfile(name: name, deviceModel: deviceModel, notes: notes)
        profiles.append(profile)
        currentProfile = profile
        saveProfiles()
        return profile
    }

    /// Update an existing profile
    func updateProfile(_ profile: MicrophoneProfile) {
        if let index = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[index] = profile
            if currentProfile?.id == profile.id {
                currentProfile = profile
            }
            saveProfiles()
        }
    }

    /// Delete a profile
    func deleteProfile(_ profile: MicrophoneProfile) {
        profiles.removeAll { $0.id == profile.id }
        if currentProfile?.id == profile.id {
            currentProfile = profiles.first
        }
        saveProfiles()
    }

    /// Set the current active profile
    func setCurrentProfile(_ profile: MicrophoneProfile) {
        currentProfile = profile
        UserDefaults.standard.set(profile.id.uuidString, forKey: currentProfileKey)
    }

    /// Duplicate a profile
    func duplicateProfile(_ profile: MicrophoneProfile, newName: String) -> MicrophoneProfile {
        var newProfile = profile
        newProfile = MicrophoneProfile(name: newName, deviceModel: profile.deviceModel, notes: profile.notes)
        newProfile.frequencyResponse = profile.frequencyResponse
        newProfile.noiseCharacteristics = profile.noiseCharacteristics
        newProfile.dynamicRange = profile.dynamicRange
        newProfile.impulseResponse = profile.impulseResponse
        newProfile.speechClarity = profile.speechClarity
        newProfile.distortion = profile.distortion
        newProfile.calculateOverallScore()

        profiles.append(newProfile)
        saveProfiles()
        return newProfile
    }

    // MARK: - Test Result Updates

    /// Update frequency response for current profile
    func updateFrequencyResponse(_ response: FrequencyResponseProfile) {
        guard var profile = currentProfile else { return }
        profile.frequencyResponse = response
        profile.lastTestedAt = Date()
        profile.calculateOverallScore()
        updateProfile(profile)
    }

    /// Update noise characteristics for current profile
    func updateNoiseCharacteristics(_ noise: NoiseProfile) {
        guard var profile = currentProfile else { return }
        profile.noiseCharacteristics = noise
        profile.lastTestedAt = Date()
        profile.calculateOverallScore()
        updateProfile(profile)
    }

    /// Update dynamic range for current profile
    func updateDynamicRange(_ dynamic: DynamicRangeProfile) {
        guard var profile = currentProfile else { return }
        profile.dynamicRange = dynamic
        profile.lastTestedAt = Date()
        profile.calculateOverallScore()
        updateProfile(profile)
    }

    /// Update impulse response for current profile
    func updateImpulseResponse(_ impulse: ImpulseProfile) {
        guard var profile = currentProfile else { return }
        profile.impulseResponse = impulse
        profile.lastTestedAt = Date()
        profile.calculateOverallScore()
        updateProfile(profile)
    }

    /// Update speech clarity for current profile
    func updateSpeechClarity(_ speech: SpeechClarityProfile) {
        guard var profile = currentProfile else { return }
        profile.speechClarity = speech
        profile.lastTestedAt = Date()
        profile.calculateOverallScore()
        updateProfile(profile)
    }

    /// Update distortion profile for current profile
    func updateDistortion(_ distortion: DistortionProfile) {
        guard var profile = currentProfile else { return }
        profile.distortion = distortion
        profile.lastTestedAt = Date()
        profile.calculateOverallScore()
        updateProfile(profile)
    }

    // MARK: - Update by Profile ID

    /// Update frequency response for a specific profile
    func updateFrequencyResponse(for profileId: UUID, response: FrequencyResponseProfile) {
        guard var profile = profiles.first(where: { $0.id == profileId }) else { return }
        profile.frequencyResponse = response
        profile.lastTestedAt = Date()
        profile.calculateOverallScore()
        updateProfile(profile)
    }

    /// Update noise characteristics for a specific profile
    func updateNoiseCharacteristics(for profileId: UUID, noise: NoiseProfile) {
        guard var profile = profiles.first(where: { $0.id == profileId }) else { return }
        profile.noiseCharacteristics = noise
        profile.lastTestedAt = Date()
        profile.calculateOverallScore()
        updateProfile(profile)
    }

    /// Update dynamic range for a specific profile
    func updateDynamicRange(for profileId: UUID, dynamic: DynamicRangeProfile) {
        guard var profile = profiles.first(where: { $0.id == profileId }) else { return }
        profile.dynamicRange = dynamic
        profile.lastTestedAt = Date()
        profile.calculateOverallScore()
        updateProfile(profile)
    }

    /// Update impulse response for a specific profile
    func updateImpulseResponse(for profileId: UUID, impulse: ImpulseProfile) {
        guard var profile = profiles.first(where: { $0.id == profileId }) else { return }
        profile.impulseResponse = impulse
        profile.lastTestedAt = Date()
        profile.calculateOverallScore()
        updateProfile(profile)
    }

    /// Update speech clarity for a specific profile
    func updateSpeechClarity(for profileId: UUID, clarity: SpeechClarityProfile) {
        guard var profile = profiles.first(where: { $0.id == profileId }) else { return }
        profile.speechClarity = clarity
        profile.lastTestedAt = Date()
        profile.calculateOverallScore()
        updateProfile(profile)
    }

    /// Update distortion for a specific profile
    func updateDistortion(for profileId: UUID, distortion: DistortionProfile) {
        guard var profile = profiles.first(where: { $0.id == profileId }) else { return }
        profile.distortion = distortion
        profile.lastTestedAt = Date()
        profile.calculateOverallScore()
        updateProfile(profile)
    }

    // MARK: - Comparison

    /// Compare two profiles
    func compare(_ profile1: MicrophoneProfile, with profile2: MicrophoneProfile) -> ProfileComparison {
        return ProfileComparison(profile1: profile1, profile2: profile2)
    }

    /// Get profiles sorted by overall score
    var profilesByScore: [MicrophoneProfile] {
        profiles.sorted { ($0.overallScore ?? 0) > ($1.overallScore ?? 0) }
    }

    /// Get profiles sorted by date
    var profilesByDate: [MicrophoneProfile] {
        profiles.sorted { $0.lastTestedAt > $1.lastTestedAt }
    }

    /// Get complete profiles only
    var completeProfiles: [MicrophoneProfile] {
        profiles.filter { $0.isComplete }
    }

    // MARK: - Persistence

    private func saveProfiles() {
        do {
            let data = try JSONEncoder().encode(profiles)
            UserDefaults.standard.set(data, forKey: profilesKey)
        } catch {
            print("Failed to save profiles: \(error)")
        }
    }

    private func loadProfiles() {
        guard let data = UserDefaults.standard.data(forKey: profilesKey) else { return }

        do {
            profiles = try JSONDecoder().decode([MicrophoneProfile].self, from: data)

            // Restore current profile
            if let currentId = UserDefaults.standard.string(forKey: currentProfileKey),
               let uuid = UUID(uuidString: currentId) {
                currentProfile = profiles.first { $0.id == uuid }
            }
        } catch {
            print("Failed to load profiles: \(error)")
        }
    }

    // MARK: - Export/Import

    /// Export profile to JSON data
    func exportProfile(_ profile: MicrophoneProfile) -> Data? {
        try? JSONEncoder().encode(profile)
    }

    /// Export profile to shareable string
    func exportProfileToString(_ profile: MicrophoneProfile) -> String? {
        guard let data = exportProfile(profile) else { return nil }
        return data.base64EncodedString()
    }

    /// Import profile from JSON data
    func importProfile(from data: Data) -> MicrophoneProfile? {
        guard let profile = try? JSONDecoder().decode(MicrophoneProfile.self, from: data) else {
            return nil
        }

        // Create new profile with new ID to avoid conflicts
        var newProfile = MicrophoneProfile(
            name: profile.name + " (Imported)",
            deviceModel: profile.deviceModel,
            notes: profile.notes
        )
        newProfile.frequencyResponse = profile.frequencyResponse
        newProfile.noiseCharacteristics = profile.noiseCharacteristics
        newProfile.dynamicRange = profile.dynamicRange
        newProfile.impulseResponse = profile.impulseResponse
        newProfile.speechClarity = profile.speechClarity
        newProfile.distortion = profile.distortion
        newProfile.calculateOverallScore()

        profiles.append(newProfile)
        saveProfiles()
        return newProfile
    }

    /// Import profile from base64 string
    func importProfile(from string: String) -> MicrophoneProfile? {
        guard let data = Data(base64Encoded: string) else { return nil }
        return importProfile(from: data)
    }

    // MARK: - Statistics

    /// Get average scores across all profiles
    var averageScores: (overall: Float, frequency: Float, noise: Float, dynamic: Float) {
        let validProfiles = profiles.filter { $0.overallScore != nil }
        guard !validProfiles.isEmpty else { return (0, 0, 0, 0) }

        let overallAvg = Float(validProfiles.compactMap { $0.overallScore }.reduce(0, +)) / Float(validProfiles.count)
        let freqAvg = validProfiles.compactMap { $0.frequencyResponse?.flatnessScore }.reduce(0, +) / Float(validProfiles.count)
        let noiseAvg = validProfiles.compactMap { $0.noiseCharacteristics?.qualityScore }.reduce(0, +) / Float(validProfiles.count)
        let dynamicAvg = validProfiles.compactMap { $0.dynamicRange?.qualityScore }.reduce(0, +) / Float(validProfiles.count)

        return (overallAvg, freqAvg, noiseAvg, dynamicAvg)
    }

    /// Get best performing profile for a specific metric
    func bestProfile(for metric: ProfileMetric) -> MicrophoneProfile? {
        switch metric {
        case .overall:
            return profiles.max { ($0.overallScore ?? 0) < ($1.overallScore ?? 0) }
        case .frequency:
            return profiles.max { ($0.frequencyResponse?.flatnessScore ?? 0) < ($1.frequencyResponse?.flatnessScore ?? 0) }
        case .noise:
            return profiles.max { ($0.noiseCharacteristics?.qualityScore ?? 0) < ($1.noiseCharacteristics?.qualityScore ?? 0) }
        case .dynamic:
            return profiles.max { ($0.dynamicRange?.qualityScore ?? 0) < ($1.dynamicRange?.qualityScore ?? 0) }
        case .latency:
            return profiles.min { ($0.impulseResponse?.latencyMs ?? .infinity) < ($1.impulseResponse?.latencyMs ?? .infinity) }
        case .clarity:
            return profiles.max { ($0.speechClarity?.clarityScore ?? 0) < ($1.speechClarity?.clarityScore ?? 0) }
        }
    }

    enum ProfileMetric {
        case overall
        case frequency
        case noise
        case dynamic
        case latency
        case clarity
    }
}
