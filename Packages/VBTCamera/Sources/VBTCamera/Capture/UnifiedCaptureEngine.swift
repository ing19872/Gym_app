import Foundation

#if canImport(AVFoundation) && os(iOS)
@preconcurrency import AVFoundation
@preconcurrency import CoreMedia
#endif

/// Configuration for the unified 60/120 fps portrait capture session.
public struct CaptureConfiguration: Codable, Equatable, Hashable, Sendable {
    public let targetFPS: Int
    public let startDelaySeconds: Int
    public let lockFocusAndExposure: Bool

    public init(
        targetFPS: Int = 60,
        startDelaySeconds: Int = 3,
        lockFocusAndExposure: Bool = true
    ) {
        self.targetFPS = targetFPS
        self.startDelaySeconds = startDelaySeconds
        self.lockFocusAndExposure = lockFocusAndExposure
    }
}

public enum CaptureEngineError: Error, Equatable, Sendable {
    case cameraUnavailable
    case invalidConfiguration
    case notRecording
    case writerFailed(String)
}

/// Platform-independent camera format descriptor used for deterministic format selection tests.
public struct CaptureFormatCandidate: Equatable, Hashable, Sendable {
    public let width: Int
    public let height: Int
    public let maxFPS: Double

    public init(width: Int, height: Int, maxFPS: Double) {
        self.width = width
        self.height = height
        self.maxFPS = maxFPS
    }

    public var is1080p: Bool {
        (width == 1920 && height == 1080) || (width == 1080 && height == 1920)
    }

    public var pixelCount: Int {
        width * height
    }
}

/// Selects the best 1080p format supporting `targetFPS`, gracefully falling back to 60 fps
/// when a device does not expose a 1080p120 format.
public enum CaptureFormatSelector: Sendable {
    public static func selectBestFormat(
        from candidates: [CaptureFormatCandidate],
        targetFPS: Int
    ) -> CaptureFormatCandidate? {
        let requested = Double(max(30, targetFPS))

        // 1. Exact 1080p meeting requested targetFPS (preferring lowest sufficient maxFPS ceiling to avoid binned overhead).
        if let exact1080p = candidates
            .filter({ $0.is1080p && $0.maxFPS >= requested })
            .min(by: { $0.maxFPS < $1.maxFPS }) {
            return exact1080p
        }

        // 2. Graceful fallback: 1080p @ >= 60 fps before dropping resolution to 720p.
        if let fallback1080p60 = candidates
            .filter({ $0.is1080p && $0.maxFPS >= 60.0 })
            .max(by: { $0.maxFPS < $1.maxFPS }) {
            return fallback1080p60
        }

        // 3. Highest resolution supporting >= 60 fps.
        if let any60 = candidates
            .filter({ $0.maxFPS >= 60.0 })
            .max(by: { $0.pixelCount < $1.pixelCount }) {
            return any60
        }

        return candidates.max(by: { $0.pixelCount < $1.pixelCount })
    }
}

#if canImport(AVFoundation) && os(iOS)
private struct SendableWriterSession: @unchecked Sendable {
    let writer: AVAssetWriter
    let input: AVAssetWriterInput
    let url: URL
}

private struct SendableSampleBuffer: @unchecked Sendable {
    let buffer: CMSampleBuffer
}

/// Unified portrait 1080p @ 60/120 fps `AVCaptureSession` + serial `AVAssetWriter` engine.
///
/// Video encoding runs exclusively on `writerQueue` so live Vision/CoreML inference on
/// `captureQueue` never drops frames or stalls disk writes.
public final class UnifiedCaptureEngine: NSObject, @unchecked Sendable {
    public let session = AVCaptureSession()

    private let configuration: CaptureConfiguration
    private let captureQueue = DispatchQueue(label: "com.gymapp.vbt.capture", qos: .userInitiated)
    private let writerQueue = DispatchQueue(label: "com.gymapp.vbt.writer", qos: .utility)
    private let stateLock = NSLock()

    private var videoDevice: AVCaptureDevice?
    private var selectedPortraitWidth = 1080
    private var selectedPortraitHeight = 1920
    private var assetWriter: AVAssetWriter?
    private var writerInput: AVAssetWriterInput?
    private var recordingURL: URL?
    private var hasStartedWritingSession = false
    private var isRecordingActive = false
    private var _onVideoFrame: (@Sendable (CMSampleBuffer) -> Void)?

    /// Thread-safe callback invoked on `captureQueue` for every captured video frame.
    public var onVideoFrame: (@Sendable (CMSampleBuffer) -> Void)? {
        get {
            stateLock.lock()
            defer { stateLock.unlock() }
            return _onVideoFrame
        }
        set {
            stateLock.lock()
            _onVideoFrame = newValue
            stateLock.unlock()
        }
    }

    public init(configuration: CaptureConfiguration = CaptureConfiguration()) {
        self.configuration = configuration
        super.init()
    }

    public func configureSession() throws {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
            throw CaptureEngineError.cameraUnavailable
        }

        session.beginConfiguration()
        defer { session.commitConfiguration() }

        for input in session.inputs {
            session.removeInput(input)
        }
        for output in session.outputs {
            session.removeOutput(output)
        }

        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else {
            throw CaptureEngineError.invalidConfiguration
        }
        session.addInput(input)

        let output = AVCaptureVideoDataOutput()
        output.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: captureQueue)
        guard session.canAddOutput(output) else {
            throw CaptureEngineError.invalidConfiguration
        }
        session.addOutput(output)

        if let connection = output.connection(with: .video),
           connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }

        try configureDeviceFormat(device: device, targetFPS: configuration.targetFPS)
        self.videoDevice = device
    }

    public func startSession() {
        captureQueue.async { [weak self] in
            guard let self, !self.session.isRunning else { return }
            self.session.startRunning()
        }
    }

    public func stopSession() {
        captureQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
    }

    /// Locks focus and exposure on the active video device once framing is ready.
    public func lockFocusAndExposureNow() throws {
        guard let device = videoDevice else { return }
        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }
        if device.isFocusModeSupported(.locked) {
            device.focusMode = .locked
        }
        if device.isExposureModeSupported(.locked) {
            device.exposureMode = .locked
        }
    }

    public func startRecording(to outputURL: URL) throws {
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try FileManager.default.removeItem(at: outputURL)
        }

        let (portraitWidth, portraitHeight) = currentPortraitDimensions()
        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true
        let keyframeInterval = max(15, configuration.targetFPS / 2)
        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: portraitWidth,
            AVVideoHeightKey: portraitHeight,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 12_000_000,
                AVVideoExpectedSourceFrameRateKey: configuration.targetFPS,
                AVVideoMaxKeyFrameIntervalKey: keyframeInterval,
                AVVideoAllowFrameReorderingKey: false
            ]
        ]

        let input = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        input.expectsMediaDataInRealTime = true
        guard writer.canAdd(input) else {
            throw CaptureEngineError.writerFailed("Cannot add AVAssetWriterInput")
        }
        writer.add(input)

        let sessionBox = SendableWriterSession(writer: writer, input: input, url: outputURL)

        stateLock.lock()
        self.assetWriter = writer
        self.writerInput = input
        self.recordingURL = outputURL
        self.isRecordingActive = true
        stateLock.unlock()

        writerQueue.async { [weak self] in
            self?.hasStartedWritingSession = false
            sessionBox.writer.startWriting()
        }
    }

    public func stopRecording() async throws -> URL {
        guard let active = takeActiveWriter() else {
            throw CaptureEngineError.notRecording
        }
        let sessionBox = SendableWriterSession(writer: active.writer, input: active.input, url: active.url)

        return try await withCheckedThrowingContinuation { continuation in
            writerQueue.async { [weak self] in
                guard let self else {
                    continuation.resume(throwing: CaptureEngineError.notRecording)
                    return
                }
                guard self.hasStartedWritingSession else {
                    sessionBox.writer.cancelWriting()
                    try? FileManager.default.removeItem(at: sessionBox.url)
                    continuation.resume(throwing: CaptureEngineError.writerFailed("No video frames were recorded"))
                    return
                }
                self.hasStartedWritingSession = false
                sessionBox.input.markAsFinished()
                sessionBox.writer.finishWriting {
                    if sessionBox.writer.status == .completed {
                        continuation.resume(returning: sessionBox.url)
                    } else {
                        let message = sessionBox.writer.error?.localizedDescription ?? "Unknown AVAssetWriter error"
                        continuation.resume(throwing: CaptureEngineError.writerFailed(message))
                    }
                }
            }
        }
    }

    private func takeActiveWriter() -> (writer: AVAssetWriter, input: AVAssetWriterInput, url: URL)? {
        stateLock.lock()
        defer { stateLock.unlock() }
        guard isRecordingActive, let writer = assetWriter, let input = writerInput, let url = recordingURL else {
            return nil
        }
        isRecordingActive = false
        assetWriter = nil
        writerInput = nil
        recordingURL = nil
        return (writer, input, url)
    }

    private func currentPortraitDimensions() -> (Int, Int) {
        stateLock.lock()
        defer { stateLock.unlock() }
        return (selectedPortraitWidth, selectedPortraitHeight)
    }

    private func configureDeviceFormat(device: AVCaptureDevice, targetFPS: Int) throws {
        let candidates: [(format: AVCaptureDevice.Format, candidate: CaptureFormatCandidate)] = device.formats.compactMap { format in
            let dims = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            let maxFPS = format.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0
            guard maxFPS > 0 else { return nil }
            return (
                format,
                CaptureFormatCandidate(width: Int(dims.width), height: Int(dims.height), maxFPS: maxFPS)
            )
        }

        guard let chosen = CaptureFormatSelector.selectBestFormat(
            from: candidates.map(\.candidate),
            targetFPS: targetFPS
        ),
        let matched = candidates.first(where: { $0.candidate == chosen }) else {
            return
        }

        let portraitW = min(chosen.width, chosen.height)
        let portraitH = max(chosen.width, chosen.height)
        stateLock.lock()
        selectedPortraitWidth = portraitW
        selectedPortraitHeight = portraitH
        stateLock.unlock()

        let effectiveFPS = min(Double(targetFPS), chosen.maxFPS)
        let frameDuration = CMTime(value: 1, timescale: CMTimeScale(max(30, Int(effectiveFPS.rounded()))))

        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }

        device.activeFormat = matched.format
        device.activeVideoMinFrameDuration = frameDuration
        device.activeVideoMaxFrameDuration = frameDuration

        if configuration.lockFocusAndExposure {
            if device.isFocusModeSupported(.locked) {
                device.focusMode = .locked
            }
            if device.isExposureModeSupported(.locked) {
                device.exposureMode = .locked
            }
        }
    }
}

extension UnifiedCaptureEngine: AVCaptureVideoDataOutputSampleBufferDelegate {
    public func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        // 1. Dispatch frame to live VBT tracker on captureQueue.
        onVideoFrame?(sampleBuffer)

        // 2. Append to AVAssetWriter on dedicated serial writerQueue without blocking captureQueue.
        stateLock.lock()
        let active = isRecordingActive
        let writer = assetWriter
        let input = writerInput
        let url = recordingURL
        stateLock.unlock()

        guard active, let writer, let input, let url else { return }
        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let sessionBox = SendableWriterSession(writer: writer, input: input, url: url)
        let sampleBox = SendableSampleBuffer(buffer: sampleBuffer)

        writerQueue.async { [weak self] in
            guard let self,
                  sessionBox.writer.status == .writing,
                  sessionBox.input.isReadyForMoreMediaData else { return }
            if !self.hasStartedWritingSession {
                self.hasStartedWritingSession = true
                sessionBox.writer.startSession(atSourceTime: pts)
            }
            sessionBox.input.append(sampleBox.buffer)
        }
    }
}
#endif
