import CoreHaptics

/// 문장 탭 하트의 진동. 심장 박동(두근), 부풀기(점점 세지는 연속 진동), 펑을 낸다.
/// 진동을 못 내는 기기(시뮬레이터)에서는 아무것도 하지 않는다.
final class HeartHaptics: @unchecked Sendable {
    static let shared = HeartHaptics()
    private var engine: CHHapticEngine?
    private var swellPlayer: CHHapticAdvancedPatternPlayer?

    private init() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        engine = try? CHHapticEngine()
        engine?.isAutoShutdownEnabled = true
        engine?.resetHandler = { [weak self] in try? self?.engine?.start() }
    }

    /// 두근. 연타가 길수록 세고, 두 박 사이가 짧아진다.
    func heartbeat(combo: Int) {
        let strength = Float(min(1, 0.5 + Double(combo) * 0.05))
        let gap = max(0.06, 0.13 - Double(combo) * 0.004)
        play([transient(at: 0, strength, 0.35), transient(at: gap, strength * 0.65, 0.2)])
    }

    /// 펑. 세게 한 번, 이어 약하게 두 번.
    func pop() {
        play([transient(at: 0, 1, 1), transient(at: 0.06, 0.8, 0.5), transient(at: 0.14, 0.5, 0.3)])
    }

    /// 놓을 때까지 3초에 걸쳐 약하게에서 세게로 오르는 연속 진동.
    func startSwell() {
        guard let engine else { return }
        do {
            try engine.start()
            let event = CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 1),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.25),
                ], relativeTime: 0, duration: 30)
            let curve = CHHapticParameterCurve(
                parameterID: .hapticIntensityControl,
                controlPoints: [
                    CHHapticParameterCurve.ControlPoint(relativeTime: 0, value: 0.15),
                    CHHapticParameterCurve.ControlPoint(relativeTime: 3, value: 1),
                ], relativeTime: 0)
            let pattern = try CHHapticPattern(events: [event], parameterCurves: [curve])
            let player = try engine.makeAdvancedPlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
            swellPlayer = player
        } catch {}
    }

    func stopSwell() {
        try? swellPlayer?.stop(atTime: CHHapticTimeImmediate)
        swellPlayer = nil
    }

    private func transient(at time: TimeInterval, _ intensity: Float, _ sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            ], relativeTime: time)
    }

    private func play(_ events: [CHHapticEvent]) {
        guard let engine else { return }
        do {
            try engine.start()
            let pattern = try CHHapticPattern(events: events, parameters: [])
            try engine.makePlayer(with: pattern).start(atTime: CHHapticTimeImmediate)
        } catch {}
    }
}
