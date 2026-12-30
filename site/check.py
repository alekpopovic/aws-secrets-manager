"""Check local Pages links, fragment targets and generated Wiki references."""
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import unquote, urlsplit
import re


class Links(HTMLParser):
    def __init__(self, path):
        super().__init__()
        self.ids = set()
        self.links = []
        self.feed(path.read_text())

    def handle_starttag(self, tag, attrs):
        for name, value in attrs:
            if name == 'id':
                self.ids.add(value)
            elif name in ('href', 'src'):
                self.links.append(value)


root = Path('doc').resolve()
pages = {file: Links(file) for file in root.glob('*.html')}
errors = []
for page, data in pages.items():
    for url in data.links:
        parsed = urlsplit(url)
        if parsed.scheme or parsed.netloc:
            continue
        target = (page.parent / unquote(parsed.path)).resolve() if parsed.path else page
        if target.is_dir():
            target /= 'index.html'
        if not target.is_file() or (parsed.fragment and target in pages
                                    and unquote(parsed.fragment) not in pages[target].ids):
            errors.append(f'{page.name} → {url}')
wiki = Path('tmp/wiki-export')
for page in wiki.glob('*.md'):
    for slug in re.findall(r'github.com/alekpopovic/aws-secrets-manager/wiki/([^#)\s]+)', page.read_text()):
        if not (wiki / (slug + '.md')).is_file():
            errors.append(f'{page.name} → {slug}')
if errors:
    raise SystemExit('\n'.join(errors))
print(f'Checked links on {len(pages)} web pages and {len(list(wiki.glob("*.md")))} Wiki files.')
