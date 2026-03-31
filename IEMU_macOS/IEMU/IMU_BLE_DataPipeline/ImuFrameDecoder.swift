//
//  ImuFrameDecoder.swift
//  Bounce Companion
//
//  Created by Moose  on 03.03.26.
//
import Foundation

struct ImuFrame {
    let seq: UInt32
    let firstTsUs: UInt64
    let sampleCount: UInt16
    let flags: UInt16
    let samples: [ImuSample]
}

struct ImuSample {
    let ts_us: UInt64
    let ax: Int16, ay: Int16, az: Int16
    let gx: Int16, gy: Int16, gz: Int16
}

enum ImuDecodeError: Error { case tooShort, badCount }

nonisolated struct ImuFrameDecoder {
    func decode(_ data: Data) throws -> ImuFrame {
        let hdrLen = 16
        let stride = 12

        guard data.count >= hdrLen else { throw ImuDecodeError.tooShort }

        let seq        = data.readLEUInt32(at: 0)
        let firstTsUs  = data.readLEUInt64(at: 4)
        let sampleCount = data.readLEUInt16(at: 12)
        let flags      = data.readLEUInt16(at: 14)

        let n = Int(sampleCount)
        let expectedLen = hdrLen + n * stride
        guard data.count >= expectedLen else { throw ImuDecodeError.badCount }

        var samples: [ImuSample] = []
        samples.reserveCapacity(n)

        var st = TsState(odrHz: 1620, rem: 0)
        var t = firstTsUs

        for i in 0..<n {
            let base = hdrLen + i * stride
            //gyro data is sent first
            let gx = data.readLEInt16(at: base + 0)
            let gy = data.readLEInt16(at: base + 2)
            let gz = data.readLEInt16(at: base + 4)
            let ax = data.readLEInt16(at: base + 6)
            let ay = data.readLEInt16(at: base + 8)
            let az = data.readLEInt16(at: base + 10)

            let ts = t
            if i + 1 < n {
                t += UInt64(tsStepUs(&st))
            }

            samples.append(ImuSample(ts_us: ts, ax: ax, ay: ay, az: az, gx: gx, gy: gy, gz: gz))
        }
        
        if seq % 2 == 0 {
            print("sample count \(sampleCount)")
            print("sample ts: \(String(describing: samples.last?.ts_us))")
        }

        return ImuFrame(seq: seq, firstTsUs: firstTsUs, sampleCount: sampleCount, flags: flags, samples: samples)
        
    }
}

struct TsState {
    var odrHz: UInt32
    var rem: UInt32 = 0
}

@inline(__always)
nonisolated func tsStepUs(_ s: inout TsState) -> UInt32 {
    s.rem &+= 1_000_000
    let dt = s.rem / s.odrHz
    s.rem = s.rem % s.odrHz
    return dt
}
