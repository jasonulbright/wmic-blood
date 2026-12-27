# Restores wmic-compat fixture files that Windows cannot write at a long path.
# Run from the root of the wmic clone. Writes to a short destination root (argument 1).
import subprocess, os, sys
dest = sys.argv[1]
lines = subprocess.run(['git', 'ls-tree', '-r', 'HEAD', 'tests/fixtures', 'assets'], capture_output=True, text=True).stdout.splitlines()
added = 0
for line in lines:
    meta, path = line.split('\t', 1)
    sha = meta.split()[2]
    target = os.path.join(dest, path)
    if not os.path.exists(target):
        os.makedirs(os.path.dirname(target), exist_ok=True)
        with open(target, 'wb') as f:
            f.write(subprocess.run(['git', 'cat-file', 'blob', sha], capture_output=True).stdout)
        added += 1
print('tracked', len(lines), 'restored', added)
