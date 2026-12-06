"""Minimal reader for classic Mac OS resource forks (raw fork, as shipped with Maelstrom).

Usage:
    res = MacResource(open("Maelstrom_Sprites", "rb").read())
    data = res.get("icl8", 200)
"""
import struct


class MacResource:
    def __init__(self, blob: bytes):
        self.blob = blob
        data_off, map_off, _data_len, _map_len = struct.unpack(">IIII", blob[:16])
        self.data_off = data_off
        m = map_off
        type_list_off, _name_list_off = struct.unpack(">HH", blob[m + 24:m + 28])
        tl = m + type_list_off
        (ntypes_m1,) = struct.unpack(">H", blob[tl:tl + 2])
        self.res = {}  # (type, id) -> bytes
        for t in range(ntypes_m1 + 1):
            e = tl + 2 + t * 8
            rtype = blob[e:e + 4].decode("mac_roman")
            count_m1, ref_off = struct.unpack(">HH", blob[e + 4:e + 8])
            for r in range(count_m1 + 1):
                re_ = tl + ref_off + r * 12
                rid, _name_off = struct.unpack(">hH", blob[re_:re_ + 4])
                doff = int.from_bytes(blob[re_ + 5:re_ + 8], "big")
                p = data_off + doff
                (length,) = struct.unpack(">I", blob[p:p + 4])
                self.res[(rtype, rid)] = blob[p + 4:p + 4 + length]

    def get(self, rtype: str, rid: int) -> bytes:
        return self.res[(rtype, rid)]

    def has(self, rtype: str, rid: int) -> bool:
        return (rtype, rid) in self.res

    def types(self):
        out = {}
        for (t, i) in self.res:
            out.setdefault(t, []).append(i)
        return {t: sorted(v) for t, v in out.items()}
