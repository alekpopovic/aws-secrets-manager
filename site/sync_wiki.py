"""Update generated Wiki pages without overwriting independent edits."""
import hashlib
import json
from pathlib import Path

from build import EXPORT, export_wiki


def sync(export, wiki):
    manifest = wiki / '.generated.json'
    if manifest.is_symlink():
        raise SystemExit('Unexpected Wiki manifest symlink')
    previous = json.loads(manifest.read_text()) if manifest.exists() else {}
    changes = {}
    for page in sorted(export.glob('*.md')):
        target = wiki / page.name
        if target.is_symlink():
            raise SystemExit(f'Unexpected Wiki symlink in {page.name}')
        old = target.read_bytes() if target.exists() else None
        new = page.read_bytes()
        if old != new:
            saved = hashlib.sha256(old).hexdigest() if old is not None else None
            if saved != previous.get(page.name):
                raise SystemExit(f'Reconcile manual edits to {page.name} before syncing.')
            changes[target] = new
        previous[page.name] = hashlib.sha256(new).hexdigest()
    for path, data in changes.items():
        path.write_bytes(data)
    manifest.write_text(json.dumps(previous, sort_keys=True, indent=2) + '\n')


if __name__ == '__main__':
    export_wiki()
    sync(EXPORT, Path('tmp/wiki'))
