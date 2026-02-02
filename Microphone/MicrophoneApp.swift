//
//  MicrophoneApp.swift
//  Microphone
//
//  Comprehensive Microphone Testing & Profiling Suite
//

import SwiftUI
#if os(iOS)
import AVFoundation
#endif

@main
struct MicrophoneApp: App {

    init() {
        #if os(iOS)
        // Configure audio session for iOS
        configureAudioSession()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            #if os(iOS)
            MicTestingView()
            #else
            ContentView()
                .frame(minWidth: 800, minHeight: 700)
            #endif
        }
        #if os(macOS)
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 900, height: 800)
        #endif
    }

    #if os(iOS)
    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetoothA2DP])
            try session.setActive(true)
        } catch {
            print("Failed to configure audio session: \(error)")
        }
    }
    #endif
}
