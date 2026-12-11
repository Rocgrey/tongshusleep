"""Resumable byte-range downloads; incomplete transfers never become source files."""
import re
import shutil
import subprocess


def fetch(url, path, limit=6_291_456):
    complete = path.with_suffix(path.suffix + ".complete")
    if path.exists() and complete.exists():
        return
    temporary = path.with_suffix(path.suffix + ".download")
    target = limit
    while not temporary.exists() or temporary.stat().st_size < target:
        offset = temporary.stat().st_size if temporary.exists() else 0
        chunk = path.with_suffix(path.suffix + ".chunk")
        header = path.with_suffix(path.suffix + ".headers")
        subprocess.run(["curl", "--fail", "--location", "--retry", "2", "--max-time", "180",
                        "--range", f"{offset}-{min(target-1, offset+1048575)}", "--dump-header", str(header),
                        "--silent", "--show-error", url, "--output", str(chunk)], check=True)
        matches = re.findall(r"content-range:\s*bytes\s+(\d+)-(\d+)/(\d+)", header.read_text(), re.I)
        if not matches:
            raise ValueError("Source did not confirm requested range: " + url)
        first, last, total = map(int, matches[-1])
        if first != offset or chunk.stat().st_size != last-first+1:
            raise ValueError("Incomplete source range: " + url)
        with temporary.open("ab") as destination, chunk.open("rb") as incoming:
            shutil.copyfileobj(incoming, destination)
        chunk.unlink()
        target = min(limit, total)
    temporary.replace(path)
    complete.touch()
