import os
import wave
import struct


FILES = [
    (0x01, "01.wav"),
    (0x02, "02.wav"),
    (0x03, "03.wav"),
    (0x05, "05.wav"),
    (0x06, "06.wav"),
    (0x07, "07.wav"),
    (0x08, "08.wav"),
    (0x0A, "0a.wav"),
    (0x0B, "0b.wav"),
    (0x10, "10.wav"),
    (0x11, "11.wav"),
    (0x12, "12.wav"),
    (0x13, "13.wav"),
    (0x14, "14.wav"),
    (0x15, "15.wav"),
    (0x16, "16.wav"),
    (0x17, "17.wav"),
    (0x18, "18.wav"),
    (0x19, "19.wav"),
    (0x1A, "1a.wav"),
]

SAMPLE_DIR = "."  # Folder with  WAV-Files
OUT_FILE = "thehand_samples.bin"

def main():
    merged = bytearray()
    bounds = {}
    ends = {}

    print(f"{'CMD':<6} {'File':<10} {'Rate':<8} {'Bits':<6} {'Ch':<4} {'Start':<10} {'End':<10}")
    print("-" * 62)

    for cmd, fname in FILES:
        path = os.path.join(SAMPLE_DIR, fname)
        if not os.path.exists(path):
            print(f"Error: {path} not found!")
            return

        with wave.open(path, "rb") as w:
            ch = w.getnchannels()
            sw = w.getsampwidth()
            rate = w.getframerate()
            frames = w.readframes(w.getnframes())

            # Convert to Mono
            if ch == 2:
                if sw == 1:
                    frames = bytes(frames[0::2])
                elif sw == 2:
                    samples = struct.unpack(f"<{len(frames)//2}h", frames)
                    mono = samples[0::2]
                    frames = struct.pack(f"<{len(mono)}h", *mono)
            if sw == 1:
                samples_16 = [((b - 128) << 8) for b in frames]
                pcm_data = struct.pack(f"<{len(samples_16)}h", *samples_16)
            elif sw == 2:
                pcm_data = frames
            else:
                raise ValueError(f"not supported Bitrate ({sw*8} Bit) in {fname}")
            while len(merged) % 4 != 0:
                merged.append(0)

            start_addr = len(merged)
            merged.extend(pcm_data)
            end_addr = len(merged)

            bounds[cmd] = start_addr
            ends[cmd] = end_addr

            print(f"0x{cmd:02X}   {fname:<10} {rate:<8} {sw*8:<6} {ch:<4} {start_addr:<10} {end_addr:<10}")

    with open(OUT_FILE, "wb") as f:
        f.write(merged)

    print("\n" + "=" * 62)
    print(f"Success! '{OUT_FILE}' generated ({len(merged)} Bytes).")
    print("=" * 62 + "\n")

if __name__ == "__main__":
    main()
