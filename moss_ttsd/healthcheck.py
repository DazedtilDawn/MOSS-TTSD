import argparse
import json
from pathlib import Path


def main() -> None:
    parser = argparse.ArgumentParser(description="Validate MOSS-TTSD output directory")
    parser.add_argument("--outdir", required=True, help="Directory produced by inference")
    parser.add_argument("--require-jsonl", action="store_true", default=True)
    args = parser.parse_args()

    outdir = Path(args.outdir).resolve()
    if not outdir.exists():
        raise SystemExit(f"missing output directory: {outdir}")

    wavs = sorted(p for p in outdir.glob("*.wav") if p.is_file() and p.stat().st_size > 0)
    output_jsonl = outdir / "output.jsonl"
    if not wavs:
        raise SystemExit(f"no non-empty wav files found in {outdir}")
    if args.require_jsonl and (not output_jsonl.exists() or output_jsonl.stat().st_size == 0):
        raise SystemExit(f"missing or empty output.jsonl in {outdir}")

    summary = {
        "outdir": str(outdir),
        "wav_count": len(wavs),
        "first_wav": str(wavs[0]),
        "output_jsonl": str(output_jsonl),
    }
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
