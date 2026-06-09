import argparse
import subprocess
import sys
from pathlib import Path


def main() -> None:
    parser = argparse.ArgumentParser(description="Thin wrapper around inference.py for MOSS-TTSD")
    parser.add_argument("--jsonl", required=True, help="Path to input JSONL")
    parser.add_argument("--outdir", required=True, help="Directory to write outputs")
    parser.add_argument("--model-path", default=str(Path("models") / "MOSS-TTSD-v1_0"))
    parser.add_argument("--codec-model-path", default=str(Path("models") / "MOSS-Audio-Tokenizer"))
    parser.add_argument("--mode", default="voice_clone_and_continuation")
    parser.add_argument("--batch-size", type=int, default=1)
    parser.add_argument("--max-new-tokens", type=int, default=None)
    parser.add_argument("--temperature", type=float, default=None)
    parser.add_argument("--top-p", type=float, default=None)
    parser.add_argument("--top-k", type=int, default=None)
    parser.add_argument("--repetition-penalty", type=float, default=None)
    args = parser.parse_args()

    repo_root = Path(__file__).resolve().parents[1]
    cmd = [
        sys.executable,
        str(repo_root / "inference.py"),
        "--model_path",
        str((repo_root / args.model_path).resolve()) if not Path(args.model_path).is_absolute() else args.model_path,
        "--codec_model_path",
        str((repo_root / args.codec_model_path).resolve()) if not Path(args.codec_model_path).is_absolute() else args.codec_model_path,
        "--input_jsonl",
        str(Path(args.jsonl).resolve()),
        "--save_dir",
        str(Path(args.outdir).resolve()),
        "--mode",
        args.mode,
        "--batch_size",
        str(args.batch_size),
        "--text_normalize",
        "--sample_rate_normalize",
    ]
    optional = {
        "--max_new_tokens": args.max_new_tokens,
        "--temperature": args.temperature,
        "--top_p": args.top_p,
        "--top_k": args.top_k,
        "--repetition_penalty": args.repetition_penalty,
    }
    for flag, value in optional.items():
        if value is not None:
            cmd.extend([flag, str(value)])

    completed = subprocess.run(cmd, cwd=repo_root)
    if completed.returncode != 0:
        raise SystemExit(completed.returncode)

    print(str(Path(args.outdir).resolve()))


if __name__ == "__main__":
    main()
