//
//  MahonyAHRS.swift
//  Bounce Companion
//
//  Created by Moose  on 24.03.26.
//

import Foundation

public struct Vec3 {
    public var x: Double
    public var y: Double
    public var z: Double

    public init(_ x: Double, _ y: Double, _ z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    public var norm: Double {
        sqrt(x * x + y * y + z * z)
    }

    public func normalized() -> Vec3 {
        let n = norm
        guard n > 1e-12 else { return Vec3(0, 0, 0) }
        return Vec3(x / n, y / n, z / n)
    }

    public static func +(lhs: Vec3, rhs: Vec3) -> Vec3 {
        Vec3(lhs.x + rhs.x, lhs.y + rhs.y, lhs.z + rhs.z)
    }

    public static func -(lhs: Vec3, rhs: Vec3) -> Vec3 {
        Vec3(lhs.x - rhs.x, lhs.y - rhs.y, lhs.z - rhs.z)
    }

    public static func *(lhs: Vec3, rhs: Double) -> Vec3 {
        Vec3(lhs.x * rhs, lhs.y * rhs, lhs.z * rhs)
    }

    public static func /(lhs: Vec3, rhs: Double) -> Vec3 {
        Vec3(lhs.x / rhs, lhs.y / rhs, lhs.z / rhs)
    }

    public static func dot(_ a: Vec3, _ b: Vec3) -> Double {
        a.x * b.x + a.y * b.y + a.z * b.z
    }

    public static func cross(_ a: Vec3, _ b: Vec3) -> Vec3 {
        Vec3(
            a.y * b.z - a.z * b.y,
            a.z * b.x - a.x * b.z,
            a.x * b.y - a.y * b.x
        )
    }
}

public struct Quaternion {
    public var w: Double
    public var x: Double
    public var y: Double
    public var z: Double

    public init(w: Double = 1.0, x: Double = 0.0, y: Double = 0.0, z: Double = 0.0) {
        self.w = w
        self.x = x
        self.y = y
        self.z = z
    }

    public mutating func normalize() {
        let n = sqrt(w * w + x * x + y * y + z * z)
        guard n > 1e-12 else {
            self = Quaternion()
            return
        }
        w /= n
        x /= n
        y /= n
        z /= n
    }

    public static func *(lhs: Quaternion, rhs: Quaternion) -> Quaternion {
        Quaternion(
            w: lhs.w * rhs.w - lhs.x * rhs.x - lhs.y * rhs.y - lhs.z * rhs.z,
            x: lhs.w * rhs.x + lhs.x * rhs.w + lhs.y * rhs.z - lhs.z * rhs.y,
            y: lhs.w * rhs.y - lhs.x * rhs.z + lhs.y * rhs.w + lhs.z * rhs.x,
            z: lhs.w * rhs.z + lhs.x * rhs.y - lhs.y * rhs.x + lhs.z * rhs.w
        )
    }

    public func gravityDirectionBodyFrame() -> Vec3 {
        // Estimated gravity direction in body frame from quaternion.
        // Matches common Mahony formulation.
        Vec3(
            2.0 * (x * z - w * y),
            2.0 * (w * x + y * z),
            w * w - x * x - y * y + z * z
        )
    }

    public func toEulerRadians() -> (roll: Double, pitch: Double, yaw: Double) {
        let sinr_cosp = 2.0 * (w * x + y * z)
        let cosr_cosp = 1.0 - 2.0 * (x * x + y * y)
        let roll = atan2(sinr_cosp, cosr_cosp)

        let sinp = 2.0 * (w * y - z * x)
        let pitch: Double
        if abs(sinp) >= 1.0 {
            pitch = copysign(.pi / 2.0, sinp)
        } else {
            pitch = asin(sinp)
        }

        let siny_cosp = 2.0 * (w * z + x * y)
        let cosy_cosp = 1.0 - 2.0 * (y * y + z * z)
        let yaw = atan2(siny_cosp, cosy_cosp)

        return (roll, pitch, yaw)
    }
}

extension Quaternion {
    public func conjugate() -> Quaternion {
        Quaternion(w: w, x: -x, y: -y, z: -z)
    }

    public func gravityVectorBodyFrame(gravityMagnitude: Double = 1.0) -> Vec3 {
        gravityDirectionBodyFrame() * gravityMagnitude
    }

    public func linearAccelerationBodyFrame(
        measuredAccel: Vec3,
        gravityMagnitude: Double = 1.0
    ) -> Vec3 {
        measuredAccel - gravityVectorBodyFrame(gravityMagnitude: gravityMagnitude)
    }
}

public struct MahonyConfiguration {
    /// Proportional gain for accel correction
    public var kp: Double = 0.2

    /// Integral gain for gyro bias adaptation
    public var ki: Double = 0.01

    /// Expected gravity magnitude in sensor accel units
    /// If accel is in m/s², use 9.80665.
    /// If accel is in g, use 1.0.
    public var gravityMagnitude: Double = 1.0

    /// Full accel trust below this relative gravity error
    /// Example: 0.08 means 8%
    public var accelTrustErrorFull: Double = 0.08

    /// Zero accel trust above this relative gravity error
    /// Example: 0.35 means 35%
    public var accelTrustErrorZero: Double = 0.35

    /// Jerk threshold for trust reduction, in accel-units per second
    /// If using m/s², a value like 30-100 may be reasonable depending on noise and motion.
    public var jerkTrustZero: Double = 8.0

    /// Gyro magnitude threshold for stationarity detection, rad/s
    public var stationaryGyroThreshold: Double = 0.08

    /// Accel relative error threshold for stationarity detection
    public var stationaryAccelError: Double = 0.03

    /// Max absolute bias estimate per axis, rad/s
    public var maxBias: Double = 0.5

    public init() {}
}

public final class MahonyAHRS {
    public private(set) var q = Quaternion()
    public private(set) var gyroBias = Vec3(0, 0, 0)

    public var config: MahonyConfiguration

    private var previousAccel: Vec3?
    private var initialized = false

    public init(config: MahonyConfiguration = MahonyConfiguration()) {
        self.config = config
    }

    public func reset() {
        q = Quaternion()
        gyroBias = Vec3(0, 0, 0)
        previousAccel = nil
        initialized = false
    }

    /// Initialize roll/pitch from accel, yaw = 0.
    /// Only call this when accel is trustworthy and the device is not under strong linear acceleration.
    public func initializeFromAccelerometer(ax: Double, ay: Double, az: Double) {
        let a = Vec3(ax, ay, az)
        guard a.norm > 1e-12 else { return }

        let an = a.normalized()

        // Assuming gravity points along +Z in navigation frame for this formulation.
        // roll/pitch from accelerometer, yaw = 0.
        let roll = atan2(an.y, an.z)
        let pitch = atan2(-an.x, sqrt(an.y * an.y + an.z * an.z))
        let yaw = 0.0

        q = Self.quaternionFromEuler(roll: roll, pitch: pitch, yaw: yaw)
        q.normalize()

        initialized = true
    }

    /// Update the filter with one IMU sample.
    ///
    /// - Parameters:
    ///   - gyro: angular rate in rad/s
    ///   - accel: acceleration in m/s² or g
    ///   - dt: timestep in seconds
    public func update(gyro: Vec3, accel: Vec3, dt: Double) {
        guard dt > 0.0 else { return }

        if !initialized {
            initializeFromAccelerometer(ax: accel.x, ay: accel.y, az: accel.z)
        }

        let accelTrust = computeAccelTrust(accel: accel, dt: dt)
        let stationary = isStationary(gyro: gyro, accel: accel)

        // Normalize accelerometer for direction-only correction
        let accelNorm = accel.norm
        let accelUnit: Vec3 = accelNorm > 1e-12 ? accel / accelNorm : Vec3(0, 0, 0)

        // Estimated gravity in body frame from current quaternion
        let v = q.gravityDirectionBodyFrame().normalized()

        // Error is cross(accel_measured, gravity_estimated)
        // This gives the correction direction.
        let error = Vec3.cross(accelUnit, v)

        // Only adapt bias when accel is trusted and motion is calm enough
        if stationary && accelTrust > 0.5 {
            gyroBias = gyroBias + error * (config.ki * dt)
            gyroBias.x = clamp(gyroBias.x, -config.maxBias, config.maxBias)
            gyroBias.y = clamp(gyroBias.y, -config.maxBias, config.maxBias)
            gyroBias.z = clamp(gyroBias.z, -config.maxBias, config.maxBias)
        }

        // Corrected gyro: subtract bias, then add proportional feedback
        let correction = error * (config.kp * accelTrust)
        let omega = (gyro - gyroBias) + correction

        // Quaternion derivative from angular velocity
        let omegaQuat = Quaternion(w: 0.0, x: omega.x, y: omega.y, z: omega.z)
        let qDot = q * omegaQuat

        q.w += 0.5 * qDot.w * dt
        q.x += 0.5 * qDot.x * dt
        q.y += 0.5 * qDot.y * dt
        q.z += 0.5 * qDot.z * dt
        q.normalize()
    }

    public var eulerRadians: (roll: Double, pitch: Double, yaw: Double) {
        q.toEulerRadians()
    }

    public var eulerDegrees: (roll: Double, pitch: Double, yaw: Double) {
        let e = q.toEulerRadians()
        let r2d = 180.0 / Double.pi
        return (e.roll * r2d, e.pitch * r2d, e.yaw * r2d)
    }

    private func computeAccelTrust(accel: Vec3, dt: Double) -> Double {
        let g = config.gravityMagnitude
        let aMag = accel.norm
        guard aMag > 1e-12 else { return 0.0 }

        // Trust from gravity magnitude closeness
        let relErr = abs(aMag - g) / max(g, 1e-12)

        let magTrust: Double
        if relErr <= config.accelTrustErrorFull {
            magTrust = 1.0
        } else if relErr >= config.accelTrustErrorZero {
            magTrust = 0.0
        } else {
            let t = (relErr - config.accelTrustErrorFull) / (config.accelTrustErrorZero - config.accelTrustErrorFull)
            magTrust = 1.0 - t
        }

        // Trust from jerk
        let jerkTrust: Double
        if let prev = previousAccel, dt > 0 {
            let jerk = (accel - prev).norm / dt
            if jerk >= config.jerkTrustZero {
                jerkTrust = 0.0
            } else {
                jerkTrust = 1.0 - (jerk / config.jerkTrustZero)
            }
        } else {
            jerkTrust = 1.0
        }

        previousAccel = accel

        // Combined trust
        return clamp(min(magTrust, jerkTrust), 0.0, 1.0)
    }

    private func isStationary(gyro: Vec3, accel: Vec3) -> Bool {
        let gyroSmall = gyro.norm < config.stationaryGyroThreshold
        let accelErr = abs(accel.norm - config.gravityMagnitude) / max(config.gravityMagnitude, 1e-12)
        let accelGood = accelErr < config.stationaryAccelError
        return gyroSmall && accelGood
    }

    private static func quaternionFromEuler(roll: Double, pitch: Double, yaw: Double) -> Quaternion {
        let cr = cos(roll * 0.5)
        let sr = sin(roll * 0.5)
        let cp = cos(pitch * 0.5)
        let sp = sin(pitch * 0.5)
        let cy = cos(yaw * 0.5)
        let sy = sin(yaw * 0.5)

        return Quaternion(
            w: cr * cp * cy + sr * sp * sy,
            x: sr * cp * cy - cr * sp * sy,
            y: cr * sp * cy + sr * cp * sy,
            z: cr * cp * sy - sr * sp * cy
        )
    }

    private func clamp(_ value: Double, _ minValue: Double, _ maxValue: Double) -> Double {
        max(minValue, min(maxValue, value))
    }
}
