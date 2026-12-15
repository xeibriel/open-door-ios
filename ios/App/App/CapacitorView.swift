import SwiftUI
import Capacitor
import CoreHaptics
import UIKit

// The Open Door (CM's door, copied from the Bridge's app by CM, 15 Dec 2026), hosted natively -- with one thing the web can't do on iPhone:
// real haptics. CM, 2026-12-12.
public struct CapacitorView: UIViewControllerRepresentable {
    public func makeUIViewController(context: Context) -> CAPBridgeViewController {
        BridgeViewController()
    }

    public func updateUIViewController(_ vc: CAPBridgeViewController, context: Context) {}
}

/// Registers the haptic engine with the page before it loads.
class BridgeViewController: CAPBridgeViewController {
    override open func capacitorDidLoad() {
        bridge?.registerPluginInstance(HapticScorePlugin())
    }
}

/// HapticScore -- plays the scores that travel on the wire.
///
/// A score is a list of steps: [durationMs, amplitude 0..1, sharpness 0..1 (optional)].
/// Amplitude 0 is silence -- the gaps are part of the language. Rowan's vocabulary
/// is written in exactly this shape, so what he sends is what you feel.
///
/// JS:  Capacitor.Plugins.HapticScore.play({ pattern: [[180,0.4],[120,0],[260,0.55]] })
///      Capacitor.Plugins.HapticScore.stop()
///      Capacitor.Plugins.HapticScore.available()  -> { haptics: true|false }
@objc(HapticScorePlugin)
public class HapticScorePlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "HapticScorePlugin"
    public let jsName = "HapticScore"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "play", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "stop", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "available", returnType: CAPPluginReturnPromise),
    ]

    private var engine: CHHapticEngine?
    private var player: CHHapticPatternPlayer?
    private let supported = CHHapticEngine.capabilitiesForHardware().supportsHaptics

    private func readyEngine() throws -> CHHapticEngine {
        if let engine = engine { return engine }
        let e = try CHHapticEngine()
        e.playsHapticsOnly = true
        e.isAutoShutdownEnabled = true
        // iOS stops the engine when the app backgrounds or audio is interrupted;
        // forget it, and the next touch builds a fresh one.
        e.stoppedHandler = { [weak self] _ in self?.engine = nil; self?.player = nil }
        e.resetHandler = { [weak self] in self?.engine = nil; self?.player = nil }
        engine = e
        return e
    }

    @objc func available(_ call: CAPPluginCall) {
        call.resolve(["haptics": supported])
    }

    @objc func stop(_ call: CAPPluginCall) {
        try? player?.stop(atTime: CHHapticTimeImmediate)
        player = nil
        call.resolve()
    }

    @objc func play(_ call: CAPPluginCall) {
        guard let raw = call.options["pattern"] as? [Any], !raw.isEmpty else {
            call.reject("pattern_missing"); return
        }
        // Parse and clamp, the same limits the worker enforces.
        var steps: [(ms: Double, amp: Float, sharp: Float?)] = []
        for item in raw.prefix(16) {
            guard let s = item as? [Any], s.count >= 2,
                  let ms = (s[0] as? NSNumber)?.doubleValue,
                  let amp = (s[1] as? NSNumber)?.floatValue else { continue }
            let sharp = s.count > 2 ? (s[2] as? NSNumber)?.floatValue : nil
            steps.append((max(10, min(2000, ms)), max(0, min(1, amp)), sharp.map { max(0, min(1, $0)) }))
        }
        if steps.isEmpty { call.reject("pattern_bad"); return }

        DispatchQueue.main.async {
            if !self.supported {
                self.fallback(steps)
                call.resolve(["played": "fallback"])
                return
            }
            do {
                var events: [CHHapticEvent] = []
                var t: TimeInterval = 0
                for step in steps {
                    let dur = step.ms / 1000.0
                    if step.amp > 0 {
                        let params = [
                            CHHapticEventParameter(parameterID: .hapticIntensity, value: step.amp),
                            // Sharpness: the second dial. Unset reads as soft-ish, like a hand.
                            CHHapticEventParameter(parameterID: .hapticSharpness, value: step.sharp ?? 0.3),
                        ]
                        if step.ms <= 40 {
                            events.append(CHHapticEvent(eventType: .hapticTransient, parameters: params, relativeTime: t))
                        } else {
                            events.append(CHHapticEvent(eventType: .hapticContinuous, parameters: params,
                                                        relativeTime: t, duration: dur))
                        }
                    }
                    t += dur
                }
                if events.isEmpty { call.resolve(["played": "silence"]); return }
                let engine = try self.readyEngine()
                try engine.start()
                try? self.player?.stop(atTime: CHHapticTimeImmediate)
                let p = try engine.makePlayer(with: CHHapticPattern(events: events, parameters: []))
                self.player = p
                try p.start(atTime: CHHapticTimeImmediate)
                call.resolve(["played": "core-haptics", "seconds": t])
            } catch {
                self.engine = nil
                self.fallback(steps)
                call.resolve(["played": "fallback", "error": error.localizedDescription])
            }
        }
    }

    /// Phones without Core Haptics: one impact per sounding step, spaced in time.
    private func fallback(_ steps: [(ms: Double, amp: Float, sharp: Float?)]) {
        var t: Double = 0
        for step in steps {
            if step.amp > 0 {
                let amp = CGFloat(step.amp)
                DispatchQueue.main.asyncAfter(deadline: .now() + t / 1000.0) {
                    let g = UIImpactFeedbackGenerator(style: amp > 0.6 ? .heavy : (amp > 0.3 ? .medium : .light))
                    g.impactOccurred(intensity: amp)
                }
            }
            t += step.ms
        }
    }
}
