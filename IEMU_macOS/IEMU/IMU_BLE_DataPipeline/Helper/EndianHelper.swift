//
//  EndianHelper.swift
//  Bounce Companion
//
//  Created by Moose  on 03.03.26.
//
import Foundation

nonisolated extension Data {
    private func check(_ o: Int, _ n: Int) {
            precondition(o >= 0 && o + n <= count, "Out of bounds read: \(o)+\(n) > \(count)")
        }
    
    func readLEUInt16(at o: Int) -> UInt16 {
        check(o, 2)
        return UInt16(self[o]) | (UInt16(self[o+1]) << 8)
    }
    func readLEInt16(at o: Int) -> Int16 {
        Int16(bitPattern: readLEUInt16(at: o))
    }
    func readLEUInt32(at o: Int) -> UInt32 {
        check(o, 4)
        return UInt32(self[o]) | (UInt32(self[o+1]) << 8) | (UInt32(self[o+2]) << 16) | (UInt32(self[o+3]) << 24)
    }
    func readLEUInt64(at o: Int) -> UInt64 {
        check(o, 8)
        var v: UInt64 = 0
        for i in 0..<8 { v |= UInt64(self[o+i]) << (8 * UInt64(i)) }
        return v
    }
}
