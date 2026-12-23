
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parent
WORKFLOW = ROOT / ".github" / "workflows" / "ios-release.yml"

def run(command):
    print(f"\n>>> {' '.join(command)}")
    subprocess.run(command, cwd=ROOT, check=True)

def main():
    if not (ROOT / ".git").exists():
        sys.exit("ERROR: This folder is not a Git repository.")

    if not WORKFLOW.is_file():
        sys.exit(f"ERROR: Workflow not found: {WORKFLOW}")

    print("[OK] Workflow file found.")

    # Stage workflow and all other project changes
    run(["git", "add", "-A"])

    # Commit only if there are staged changes
    result = subprocess.run(
        ["git", "diff", "--cached", "--quiet"],
        cwd=ROOT
    )

    if result.returncode == 0:
        print("[INFO] No changes to commit.")
    else:
        run(["git", "config", "user.name", "TWS Connect Developer"])
        run(["git", "config", "user.email", "developer@users.noreply.github.com"])
        run(["git", "commit", "-m", "Update TWS Connect automatic IPA release"])

    # Push current branch
    branch = subprocess.check_output(
        ["git", "branch", "--show-current"],
        cwd=ROOT,
        text=True
    ).strip()

    if not branch:
        sys.exit("ERROR: No current Git branch.")

    run(["git", "push", "-u", "origin", branch])

    print("\n[SUCCESS] Changes committed and pushed!")
    print("[INFO] GitHub Actions should start automatically.")

if __name__ == "__main__":
    main()
