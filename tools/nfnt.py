"""Reader for classic Mac OS NFNT/FONT bitmap font resources (Inside Macintosh: Text, 4-66)."""
import struct


class NFNT:
    def __init__(self, data: bytes):
        (self.fontType, self.firstChar, self.lastChar, self.widMax, self.kernMax, self.nDescent,
         self.fRectWidth, self.fRectHeight, owTLoc, self.ascent, self.descent, self.leading,
         self.rowWords) = struct.unpack(">13h", data[:26])
        rowbytes = self.rowWords * 2
        h = self.fRectHeight
        self.rowbytes = rowbytes
        self.strike = data[26:26 + rowbytes * h]
        n = self.lastChar - self.firstChar + 3      # + missing glyph + end marker
        p = 26 + rowbytes * h
        self.loc = list(struct.unpack(">%dH" % n, data[p:p + n * 2]))
        ow_pos = 16 + owTLoc * 2                     # owTLoc counts words from its own field (offset 16)
        self.ow = list(struct.unpack(">%dh" % n, data[ow_pos:ow_pos + n * 2]))

    def glyph(self, ch):
        """(rows of pixel lists (1=ink), advance width, origin offset) for character code ch, or None."""
        i = ch - self.firstChar
        if i < 0 or ch > self.lastChar or self.ow[i] == -1:
            return None
        x0, x1 = self.loc[i], self.loc[i + 1]
        offset = (self.ow[i] >> 8) & 0xFF
        width = self.ow[i] & 0xFF
        rows = []
        for y in range(self.fRectHeight):
            row = []
            for x in range(x0, x1):
                byte = self.strike[y * self.rowbytes + x // 8]
                row.append((byte >> (7 - x % 8)) & 1)
            rows.append(row)
        return rows, width, offset + self.kernMax
