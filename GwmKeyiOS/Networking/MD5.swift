import Foundation

/// 轻量 MD5 实现（CryptoKit 不提供 MD5，安卓端签名链路用到）
enum MD5 {
    static func hash(_ string: String) -> String {
        let bytes = Array(string.utf8)
        let digest = compute(bytes)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// 字节级 MD5（供 EVP_BytesToKey 使用，返回 16 字节 digest）
    static func bytes(_ input: [UInt8]) -> [UInt8] {
        return compute(input)
    }

    private static let s: [UInt32] = [
        7, 12, 17, 22,  7, 12, 17, 22,  7, 12, 17, 22,  7, 12, 17, 22,
        5,  9, 14, 20,  5,  9, 14, 20,  5,  9, 14, 20,  5,  9, 14, 20,
        4, 11, 16, 23,  4, 11, 16, 23,  4, 11, 16, 23,  4, 11, 16, 23,
        6, 10, 15, 21,  6, 10, 15, 21,  6, 10, 15, 21,  6, 10, 15, 21
    ]
    private static let k: [UInt32] = (0..<64).map { UInt32(floor(abs(sin(Double($0 + 1))) * 4294967296.0)) }

    private static func compute(_ input: [UInt8]) -> [UInt8] {
        var msg = input
        let bitLen = UInt64(msg.count) * 8
        msg.append(0x80)
        while msg.count % 64 != 56 { msg.append(0) }
        // MD5 要求 64 位长度按【小端】追加（低字节在前），写成大端会导致非空输入 MD5 全错
        for i in 0..<8 {
            msg.append(UInt8((bitLen >> UInt64(i * 8)) & 0xff))
        }

        var a0: UInt32 = 0x67452301, b0: UInt32 = 0xefcdab89
        var c0: UInt32 = 0x98badcfe, d0: UInt32 = 0x10325476

        for chunk in stride(from: 0, to: msg.count, by: 64) {
            var m = [UInt32](repeating: 0, count: 16)
            for j in 0..<16 {
                let o = chunk + j * 4
                m[j] = UInt32(msg[o]) | (UInt32(msg[o+1]) << 8) | (UInt32(msg[o+2]) << 16) | (UInt32(msg[o+3]) << 24)
            }
            var a = a0, b = b0, c = c0, d = d0
            for i in 0..<64 {
                let f: UInt32
                var g: Int
                if i < 16 { f = (b & c) | (~b & d); g = i }
                else if i < 32 { f = (d & b) | (~d & c); g = (5 * i + 1) % 16 }
                else if i < 48 { f = b ^ c ^ d; g = (3 * i + 5) % 16 }
                else { f = c ^ (b | ~d); g = (7 * i) % 16 }
            let tmp = d
            d = c
            c = b
            // MD5 需要「循环左移」(rotate left)：移出的高位补到低位。
            // 注意 Swift 的 &<< 是 masking left shift（丢弃高位、低位补 0），不是循环移位，
            // 曾导致 EVP_BytesToKey 派生出错误 AES 密钥，服务端解不开 body 返回 code=-6。
            let sum = a &+ f &+ k[i] &+ m[g]
            let rotated = (sum &<< s[i]) | (sum >> (32 - s[i]))
            b = b &+ rotated
            a = tmp
            }
            a0 = a0 &+ a; b0 = b0 &+ b; c0 = c0 &+ c; d0 = d0 &+ d
        }
        let out = [a0, b0, c0, d0].flatMap { w in
            (0..<4).map { UInt8((w >> UInt32($0 * 8)) & 0xff) }
        }
        return out
    }
}
