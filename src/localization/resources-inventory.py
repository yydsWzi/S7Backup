import argparse
import json
from pathlib import Path
import struct

class Resources:
    def __init__(self, data):
        self.data = data
        self.position = 0

    def take(self, size):
        value = self.data[self.position:self.position + size]
        if len(value) != size:
            raise ValueError("Truncated .resources stream")
        self.position += size
        return value

    def uint(self):
        return struct.unpack("<I", self.take(4))[0]

    def varint(self):
        value = 0
        for offset in range(0, 35, 7):
            byte = self.take(1)[0]
            value |= (byte & 127) << offset
            if not byte & 128:
                return value
        raise ValueError("Invalid 7-bit encoded integer")

    def string(self, encoding="utf-8"):
        return self.take(self.varint()).decode(encoding)

    def entries(self):
        if self.uint() != 0xBEEFCACE:
            raise ValueError("Unexpected .resources magic")
        manager_version, header_size = self.uint(), self.uint()
        if manager_version < 1:
            raise ValueError("Unsupported resource manager version")
        self.position += header_size
        if self.uint() != 2:
            raise ValueError("Only v2 .resources streams are supported")
        count, type_count = self.uint(), self.uint()
        types = [self.string() for _ in range(type_count)]
        self.position = (self.position + 7) // 8 * 8
        self.position += 4 * count
        offsets = [self.uint() for _ in range(count)]
        data_start, names_start = self.uint(), self.position
        pairs = []
        for offset in offsets:
            self.position = names_start + offset
            name = self.string("utf-16le")
            pairs.append((self.uint(), name))
        pairs.sort()
        for position, (offset, name) in enumerate(pairs):
            self.position = data_start + offset
            kind = self.varint()
            data_end = data_start + pairs[position + 1][0] if position + 1 < len(pairs) else len(self.data)
            if kind == 1:
                yield name, "String", self.string()
            if kind >= 64:
                type_name = types[kind - 64]
                yield name, type_name, self.data[self.position:data_end]

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("raw", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    messages = []
    for file in sorted(args.raw.glob("*/*.resources")):
        for key, kind, value in sorted(Resources(file.read_bytes()).entries()):
            if kind == "String" and value.strip():
                messages.append([file.parent.name, file.name, key, value])
    args.destination.write_text(json.dumps(messages, ensure_ascii=False, indent=2)+"\n", encoding="utf-8")

if __name__ == "__main__":
    main()
