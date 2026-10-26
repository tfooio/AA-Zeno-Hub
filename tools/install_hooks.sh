#!/bin/sh
# OPT-IN. Re-syncs the executor's Zeno Hub/Dev copy (what autoexec loads) after every commit, merge and checkout
# made in this repo, including ones made outside Claude. .git/hooks is not versioned, so run it once per clone:
#   sh tools/install_hooks.sh
cd "$(git rev-parse --show-toplevel)" || exit 1
for h in post-commit post-merge post-checkout; do
  cat > ".git/hooks/$h" <<'EOF'
#!/bin/sh
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(git rev-parse --show-toplevel)/tools/sync.ps1" >/dev/null 2>&1 || true
EOF
  chmod +x ".git/hooks/$h"
done
echo "installed post-commit, post-merge and post-checkout hooks (to remove: delete those three files in .git/hooks)"
