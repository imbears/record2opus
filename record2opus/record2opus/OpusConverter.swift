//
//  OpusConverter.swift
//  demo1
//
//  Created by imbears on 2026/4/29.
//

import Foundation
import AVFoundation
import opus

/// Opus 编码错误
enum OpusConverterError: Error {
    case encoderCreateFailed
    case encodingFailed(Int32)
    case conversionFailed
    case invalidBuffer
    case invalidInputFormat
}

/// 将 PCM 数据转换为 Opus 格式的工具
/// 输出规格：采样率 16000 Hz，单声道，帧长 20ms
class OpusConverter {
    // MARK: - 配置参数
    private let targetSampleRate: Int32 = 16000
    private let targetChannels: Int32 = 1
    private let frameDuration: TimeInterval = 0.02  // 20ms
    private var frameSamples: Int32 {
        return Int32(Double(targetSampleRate) * frameDuration)
    }
    
    // MARK: - Opus 编码器
    private var opusEncoder: OpaquePointer?
    private let encoderBitrate: Int32 = 64000  // 可根据需要调整
    
    // MARK: - 重采样与格式转换
    private var resampler: AVAudioConverter?
    private let resampleQueue = DispatchQueue(label: "opus.converter.resample")
    private var pcmBuffer = Data()  // 存储转换后的目标格式 PCM 数据（Int16 交错）
    
    // 输入格式（由外部提供，每次处理需要一致）
    private var currentInputFormat: AVAudioFormat?
    
    // MARK: - 初始化与清理
    init() {
        setupOpusEncoder()
    }
    
    deinit {
        destroyOpusEncoder()
    }
    
    private func setupOpusEncoder() {
        var error: Int32 = 0
        let encoder = opus_encoder_create(targetSampleRate, targetChannels, OPUS_APPLICATION_VOIP, &error)
        guard error == OPUS_OK, let encoder = encoder else {
            print("Failed to create Opus encoder: \(error)")
            return
        }
        opusEncoder = encoder
//        // 设置比特率
//        opus_encoder_ctl(encoder, OPUS_SET_BITRATE(encoderBitrate))
//        // 启用 VBR
//        opus_encoder_ctl(encoder, OPUS_SET_VBR(1))
//        // 设置复杂度（约 5，平衡性能与质量）
//        opus_encoder_ctl(encoder, OPUS_SET_COMPLEXITY(5))
    }
    
    private func destroyOpusEncoder() {
        if let encoder = opusEncoder {
            opus_encoder_destroy(encoder)
            opusEncoder = nil
        }
    }
    
    // MARK: - 公共方法：编码 PCM 数据（支持任意采样率/声道）
    /// 处理输入的 PCM 数据块，返回零个或多个 Opus 数据包
    /// - Parameters:
    ///   - pcmData: 交错 PCM 数据，Int16 格式，小端序
    ///   - sampleRate: 原始采样率
    ///   - channels: 原始声道数
    /// - Returns: Opus 数据包数组，可能为空（数据不足一帧时）
    func encode(pcmData: Data, sampleRate: Int, channels: Int) throws -> [Data] {
        guard let encoder = opusEncoder else {
            throw OpusConverterError.encoderCreateFailed
        }
        
        // 创建输入格式
        let inputFormat = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: Double(sampleRate),
            channels: AVAudioChannelCount(channels),
            interleaved: true
        )
        guard let inputFormat = inputFormat else {
            throw OpusConverterError.invalidInputFormat
        }
        
        // 若输入格式发生变化，重置重采样器
        if currentInputFormat != inputFormat {
            resetResampler(inputFormat: inputFormat)
            currentInputFormat = inputFormat
            pcmBuffer.removeAll()
        }
        
        // 将输入数据转换为目标格式 (16000 Hz, 单声道)
        let convertedData = try convertToTargetFormat(pcmData: pcmData, inputFormat: inputFormat)
        
        // 追加到缓冲区
        pcmBuffer.append(convertedData)
        
        // 尝试提取完整帧进行编码
        return try extractAndEncodeFrames(encoder: encoder)
    }
    
    // MARK: - 重采样与声道转换 (使用 AVAudioConverter)
    private func resetResampler(inputFormat: AVAudioFormat) {
        let targetFormat = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: Double(targetSampleRate),
            channels: AVAudioChannelCount(targetChannels),
            interleaved: true
        )
        guard let targetFormat = targetFormat else { return }
        
        resampler = AVAudioConverter(from: inputFormat, to: targetFormat)
        resampler?.sampleRateConverterQuality = AVAudioQuality.high.rawValue
    }
    
    private func convertToTargetFormat(pcmData: Data, inputFormat: AVAudioFormat) throws -> Data {
        guard let resampler = resampler else {
            throw OpusConverterError.conversionFailed
        }
        
        // 构建输入 PCM 缓冲区
        let frameCount = pcmData.count / (Int(inputFormat.streamDescription.pointee.mBytesPerFrame))
        guard frameCount > 0 else { return Data() }
        
        let inputBuffer = AVAudioPCMBuffer(pcmFormat: inputFormat, frameCapacity: AVAudioFrameCount(frameCount))
        inputBuffer?.frameLength = AVAudioFrameCount(frameCount)
        
        // 拷贝数据
        let bytesPerFrame = Int(inputFormat.streamDescription.pointee.mBytesPerFrame)
        var audioBuffer = inputBuffer?.audioBufferList.pointee.mBuffers
        audioBuffer?.mData?.copyMemory(from: (pcmData as NSData).bytes, byteCount: pcmData.count)
        audioBuffer?.mDataByteSize = UInt32(pcmData.count)
        
        guard let sourceBuffer = inputBuffer else {
            throw OpusConverterError.invalidBuffer
        }
        
        // 输出格式
        let targetFormat = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: Double(targetSampleRate),
            channels: AVAudioChannelCount(targetChannels),
            interleaved: true
        )!
        
        // 计算输出缓冲区容量
        let maxOutputFrames = AVAudioFrameCount(Double(frameCount) * targetFormat.sampleRate / sourceBuffer.format.sampleRate) + 1
        guard let outputBuffer = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: maxOutputFrames) else {
            throw OpusConverterError.conversionFailed
        }
        
        // 执行转换
        var error: NSError?
        let inputBlock: AVAudioConverterInputBlock = { _, outStatus in
            outStatus.pointee = .haveData
            return sourceBuffer
        }
        resampler.convert(to: outputBuffer, error: &error, withInputFrom: inputBlock)
        
        if let error = error {
            print("Resampling error: \(error)")
            throw OpusConverterError.conversionFailed
        }
        
        // 提取转换后的 Int16 数据
        guard let channelData = outputBuffer.int16ChannelData else {
            return Data()
        }
        let outputFrameCount = Int(outputBuffer.frameLength)
        let outputChannels = Int(targetFormat.channelCount)
        var result = Data()
        for frame in 0..<outputFrameCount {
            for ch in 0..<outputChannels {
                var sample = channelData[ch][frame]
                let sampleData = Data(bytes: &sample, count: MemoryLayout<Int16>.size)
                result.append(sampleData)
            }
        }
        return result
    }
    
    // MARK: - Opus 编码与帧切分
    private func extractAndEncodeFrames(encoder: OpaquePointer) throws -> [Data] {
        var packets = [Data]()
        let bytesPerSample = 2  // Int16
        let frameBytes = Int(frameSamples) * bytesPerSample  // 每帧字节数
        
        while pcmBuffer.count >= frameBytes {
            // 取出一帧数据
            let frameData = pcmBuffer.prefix(frameBytes)
            pcmBuffer.removeFirst(frameBytes)
            
            // 转换为 Int16 数组
            let samples = frameData.withUnsafeBytes { (ptr: UnsafeRawBufferPointer) -> [Int16] in
                let int16Ptr = ptr.bindMemory(to: Int16.self)
                return Array(int16Ptr)
            }
            
            // 编码为 Opus
            var opusPacket = [UInt8](repeating: 0, count: 4000)  // 最大包大小
            let encodedLength = opus_encode(encoder, samples, Int32(samples.count), &opusPacket, 4000)
            if encodedLength < 0 {
                throw OpusConverterError.encodingFailed(encodedLength)
            }
            let packetData = Data(bytes: opusPacket, count: Int(encodedLength))
            packets.append(packetData)
        }
        return packets
    }
    
    // MARK: - 重置状态（录音停止时调用）
    func reset() {
        resampleQueue.sync {
            pcmBuffer.removeAll()
            currentInputFormat = nil
            resampler = nil
        }
    }
}
