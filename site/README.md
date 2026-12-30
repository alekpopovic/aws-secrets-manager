# Documentation build

Run from the repository root with Python 3.10+ and the development Ruby version.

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

Edit the root Markdown files. The navigation in `site/build.py` determines the page names in both formats. The Wiki export includes Home, the sidebar and the footer. Review the diff against the current Wiki before pushing to preserve any edits made through GitHub.

```sh
git clone git@github.com:alekpopovic/aws-secrets-manager.wiki.git tmp/wiki
cp tmp/wiki-export/*.md tmp/wiki/
git -C tmp/wiki add -- '*.md'
git -C tmp/wiki diff --cached
```

Use a fresh clone or update an existing one before copying. Reconcile changes in the source guides, rebuild and commit the reviewed Wiki files in `tmp/wiki`.
