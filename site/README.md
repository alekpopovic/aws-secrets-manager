# Documentation build

Run from the repository root with Python 3.11+ and the development Ruby version.

```sh
export QUALITY_TOOLS=1
bundle install
bundle exec yard doc --fail-on-warning -o doc/api
python3 -m venv tmp/venv
tmp/venv/bin/pip install -r site/requirements.txt
tmp/venv/bin/python site/build.py
tmp/venv/bin/python site/check.py
python3 -m http.server --bind 127.0.0.1 --directory doc 8000
```

Open http://127.0.0.1:8000/ for the landing page and /api/ for the YARD index. GitHub Pages builds these on changes to guides, site assets or the library. Existing YARD bookmarks redirect to the corresponding API pages.

Edit the root Markdown files. The navigation in `site/build.py` determines the page names in both formats. The Wiki export includes Home, the sidebar and the footer.

After the documentation build passes on main, GitHub Actions syncs generated pages with the repository Wiki. The job compares the current content to hashes in the Wiki's `.generated.json` before writing. It leaves unrelated pages alone and stops on manual changes or deletions. Renames require a separate review of old pages.

To investigate a conflict, clone the Wiki or fast-forward an existing checkout. Compare the affected file with `tmp/wiki-export` and reconcile the edit in the root Markdown source. For a deliberate replacement, review and copy only the reconciled page into the Wiki checkout. Then run the following commands.

```sh
python3 -B site/sync_wiki.py
git -C tmp/wiki diff
git -C tmp/wiki status --short
```

Commit the reviewed changes including the manifest in the Wiki checkout. Rerun the documentation workflow to verify the result.
