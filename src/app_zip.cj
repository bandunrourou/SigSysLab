package cjsim

import std.collection.*

// ---------- 最小 ZIP 写入器（store 方法，不压缩） ----------
// 为什么自己写：仓颉 std 没有 zip/zlib，而报告（.docx）与归档（.zip）都必须是标准 ZIP。
// 只做 store（method=0）——docx 内部部件本来就是已压缩的 PNG/XML 混合体，
// 再压一次收益有限，而 store 只需 CRC32 + 头结构，几百 KB 完全可以接受。
// 结构：local file header × N → central directory × N → EOCD。

func crc32Of(b: Array<UInt8>): UInt32 {
    var c: UInt32 = 0xFFFFFFFF
    var i: Int64 = 0
    let n = Int64(b.size)
    while (i < n) {
        c = c ^ UInt32(b[i])
        var k = 0
        while (k < 8) {
            if ((c & UInt32(1)) != UInt32(0)) {
                c = (c >> 1) ^ UInt32(0xEDB88320)
            } else {
                c = c >> 1
            }
            k += 1
        }
        i += 1
    }
    return c ^ UInt32(0xFFFFFFFF)
}

func pushByte(out: ArrayList<UInt8>, v: Int64): Unit {
    out.add(UInt8(v & 0xFF))
}

func pushU16(out: ArrayList<UInt8>, v: Int64): Unit {
    pushByte(out, v & 0xFFFF)
    pushByte(out, (v >> 8) & 0xFFFF)
}

func pushU32(out: ArrayList<UInt8>, v: Int64): Unit {
    pushByte(out, v & 0xFFFFFFFF)
    pushByte(out, (v >> 8) & 0xFFFFFFFF)
    pushByte(out, (v >> 16) & 0xFFFFFFFF)
    pushByte(out, (v >> 24) & 0xFFFFFFFF)
}

func pushBytes(out: ArrayList<UInt8>, b: Array<UInt8>): Unit {
    var i: Int64 = 0
    let n = Int64(b.size)
    while (i < n) {
        out.add(b[i])
        i += 1
    }
}

// 固定时间戳：1980-01-01 00:00，保证同一份输入产生逐字节相同的 ZIP（便于校验和比对）
func dosDate(): Int64 {
    return (0 << 9) | (1 << 5) | 1
}

// entries: (ZIP 内部路径, 内容)。路径统一 UTF-8，置 0x0800 标志位。
public func buildStoreZip(entries: ArrayList<(String, Array<UInt8>)>): Array<UInt8> {
    let out = ArrayList<UInt8>()
    let names = ArrayList<Array<UInt8>>()
    let crcs = ArrayList<Int64>()
    let offs = ArrayList<Int64>()
    var i: Int64 = 0
    let n = Int64(entries.size)
    while (i < n) {
        let name = entries[i][0]
        let data = entries[i][1]
        let nb = name.toArray()
        names.add(nb)
        let crc = Int64(crc32Of(data))
        crcs.add(crc)
        offs.add(Int64(out.size))
        pushU32(out, 0x04034b50)
        pushU16(out, 20)          // version needed
        pushU16(out, 0x0800)      // UTF-8 名
        pushU16(out, 0)           // method = store
        pushU16(out, 0)           // time
        pushU16(out, dosDate())
        pushU32(out, crc)
        pushU32(out, Int64(data.size))
        pushU32(out, Int64(data.size))
        pushU16(out, Int64(nb.size))
        pushU16(out, 0)           // extra len
        pushBytes(out, nb)
        pushBytes(out, data)
        i += 1
    }
    let cdStart = Int64(out.size)
    i = 0
    while (i < n) {
        let nb = names[i]
        pushU32(out, 0x02014b50)
        pushU16(out, 20)          // version made by
        pushU16(out, 20)          // version needed
        pushU16(out, 0x0800)
        pushU16(out, 0)
        pushU16(out, 0)
        pushU16(out, dosDate())
        pushU32(out, crcs[i])
        pushU32(out, Int64(entries[i][1].size))
        pushU32(out, Int64(entries[i][1].size))
        pushU16(out, Int64(nb.size))
        pushU16(out, 0)           // extra
        pushU16(out, 0)           // comment
        pushU16(out, 0)           // disk
        pushU16(out, 0)           // internal attr
        pushU32(out, 0)           // external attr
        pushU32(out, offs[i])
        pushBytes(out, nb)
        i += 1
    }
    let cdSize = Int64(out.size) - cdStart
    pushU32(out, 0x06054b50)
    pushU16(out, 0)
    pushU16(out, 0)
    pushU16(out, n)
    pushU16(out, n)
    pushU32(out, cdSize)
    pushU32(out, cdStart)
    pushU16(out, 0)
    return out.toArray()
}
