"""Build GitHub Pages and an importable GitHub Wiki from the project guides."""
import hashlib
import json
import re
import shutil
from zipfile import ZIP_DEFLATED, ZipFile
from html import escape, unescape
from pathlib import Path


REPO = 'https://github.com/alekpopovic/aws-secrets-manager'
BASE = 'https://www.alekpopovic.com/aws-secrets-manager/'
WIKI = REPO + '/wiki'
GEM = 'https://rubygems.org/gems/aws-secrets-manager'
OUT = Path('doc')
EXPORT = Path('tmp/wiki-export')
VERSION = re.search(r'VERSION = "(.+)"', Path('lib/aws_secrets_manager/version.rb').read_text())[1]
GROUPS = {
    'Get started': {'README': 'Quickstart', 'GUIDE': 'Application guide', 'CONFIGURATION': 'Configuration',
                    'AWS_IAM': 'AWS IAM', 'CLI': 'Command line'},
    'Run in production': {'CACHING': 'Caching', 'ROTATION': 'Rotation', 'OBSERVABILITY': 'Observability',
                          'TROUBLESHOOTING': 'Troubleshooting', 'FAQ': 'FAQ'},
    'Understand the gem': {'ARCHITECTURE': 'Architecture', 'PERFORMANCE': 'Performance',
                           'BENCHMARKS': 'Benchmarks', 'MIGRATION': 'Migration'},
    'Project': {'CHANGELOG': 'Changelog', 'ROADMAP': 'Roadmap', 'CONTRIBUTING': 'Contributing',
                'SECURITY': 'Security', 'CODE_OF_CONDUCT': 'Code of conduct'},
}
PAGES = {key: title for group in GROUPS.values() for key, title in group.items()}


def slug(key):
    return PAGES[key].replace(' ', '-')


def link(key, wiki=False):
    return WIKI + '/' + slug(key) if wiki else slug(key).lower() + '.html'


def source(key, wiki):
    text = Path(key + '.md').read_text()
    if key == 'README':
        text = '# Quickstart\n\nRead plaintext, JSON or binary secrets from Ruby. Start with a stubbed client, then configure a workload role for AWS.\n\n' + text[text.index('## Install'):]
    if key == 'CHANGELOG':
        text = '# Changelog\n\n' + text
    if not wiki:
        text = re.sub(r'```mermaid.*?```', 'On a cache hit the reader returns typed values directly. A miss goes through the regional SDK client and parser. Loads pass through field selection and conflict checks before writing to ENV.\n\n[View the flow diagram](' + WIKI + '/Architecture)', text, flags=re.S)

    def rewrite(match):
        path, anchor, fragment = match[1].partition('#')
        if path.endswith('.md') and path[:-3] in PAGES:
            target = link(path[:-3], wiki)
        elif path.endswith('/'):
            target = REPO + '/tree/main/' + path
        else:
            target = REPO + '/blob/main/' + path
        return '](' + target + anchor + fragment + ')'

    return re.sub(r'\]\((?!https?:|#|mailto:)([^)]+)\)', rewrite, text)


def asset(name):
    digest = hashlib.sha256((OUT / name).read_bytes()).hexdigest()[:12]
    return f'{name}?v={digest}'


def layout(title, content, current=''):
    return f'''<!doctype html>
<html lang="en"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{escape(title)} · AWS Secrets Manager for Ruby</title>
<meta name="description" content="Read and validate AWS secrets in Ruby, Rails and Rack. Explore typed fields, cache settings, rotation, ENV loading and CLI examples.">
<meta property="og:image" content="{BASE}brand/social.png"><meta property="og:title" content="{escape(title)} · AWS Secrets Manager for Ruby">
<meta name="twitter:card" content="summary_large_image">
<link rel="canonical" href="{BASE}{link(current) if current else ''}">
<link rel="icon" href="brand/mark.svg" type="image/svg+xml">
<link rel="stylesheet" href="{asset('style.css')}"><link rel="stylesheet" href="{asset('syntax.css')}"><script defer src="{asset('app.js')}"></script></head>
<body><a class="skip" href="#main">Skip to content</a>
<header><div class="wrap bar"><a class="brand" href="./"><img width="36" height="36" src="brand/mark.svg" alt="">aws-secrets-manager</a>
<nav><a href="quickstart.html">Guides</a><a href="api/">API</a><a href="{WIKI}">Wiki</a><a href="{REPO}">GitHub ↗</a></nav>
<button id="find" aria-label="Search documentation"><svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="10" cy="10" r="7"/><path d="m15 15 6 6"/></svg>Search <kbd>/</kbd></button></div></header>
<dialog aria-label="Search documentation"><div class="search"><input aria-label="Search" placeholder="Search guides and examples" type="search"><button aria-label="Close search">Esc</button></div><div id="results"></div></dialog>
<main id="main" class="wrap">{content}</main>
<footer class="wrap"><span>Independent Ruby gem · <a href="{REPO}/blob/main/LICENSE.txt">MIT license</a></span>
<a href="{GEM}">RubyGems</a><a href="{REPO}/releases">Releases</a><a href="{REPO}/packages">Packages</a><a href="brand-kit.zip" download>Brand kit ↓</a><a href="security.html">Security</a></footer></body></html>'''


def sidebar(current):
    items = ''
    for group, pages in GROUPS.items():
        items += f'<h3>{group}</h3>'
        for key, title in pages.items():
            state = ' aria-current="page"' if key == current else ''
            items += f'<a href="{link(key)}"{state}>{title}</a>'
    return '<aside><button id="menu" aria-expanded="false">All guides ＋</button><div>' + items + '</div></aside>'


def integrate_api():
    api = OUT / 'api'
    # YARD normally starts on README. Use its class index for the API landing page.
    shutil.copyfile(api / '_index.html', api / 'index.html')
    for file in api.rglob('*.html'):
        html = file.read_text()
        if file.name == 'file.README.html':
            for key in PAGES:
                html = html.replace(f'href="{key}.md', f'href="../{link(key)}')
            html = html.replace('href="examples/"', f'href="{REPO}/tree/main/examples/"')
            html = html.replace('href="examples/', f'href="{REPO}/blob/main/examples/')
            for path in ['brand/README.md', 'LICENSE.txt']:
                html = html.replace(f'href="{path}"', f'href="{REPO}/blob/main/{path}"')
        menu = '<div id="menu">'
        if menu in html and 'data-project-home' not in html:
            html = html.replace(menu, menu + f'<a data-project-home href="{BASE}">Ruby guides</a> · ')
        file.write_text(html)
        # Preserve bookmarks to the original YARD URLs, including method fragments.
        old = OUT / file.relative_to(api)
        if old.name != 'index.html':
            old.parent.mkdir(parents=True, exist_ok=True)
            dest = BASE + 'api/' + file.relative_to(api).as_posix()
            old.write_text(f'<!doctype html><meta charset="utf-8"><title>API reference</title>'
                           f'<script>location.replace("{dest}"+location.search+location.hash)</script>'
                           f'<a href="{dest}">Continue to the API reference</a>')


def export_wiki():
    EXPORT.mkdir(parents=True, exist_ok=True)
    wiki_nav = f'[Home]({WIKI}) · [Website]({BASE}) · [API]({BASE}api/)\n'
    for group, pages in GROUPS.items():
        wiki_nav += f'\n**{group}**\n\n'
        wiki_nav += ''.join(f'- [{name}]({link(key, True)})\n' for key, name in pages.items())
    (EXPORT / '_Sidebar.md').write_text(wiki_nav)
    (EXPORT / '_Footer.md').write_text(f'[Repository]({REPO}) · [RubyGems]({GEM}) · [Releases]({REPO}/releases) · [Packages]({REPO}/packages) · [Examples]({REPO}/tree/main/examples) · [Discussions]({REPO}/discussions)\n')
    (EXPORT / 'Home.md').write_text(f'''[![AWS Secrets Manager for Ruby](https://raw.githubusercontent.com/alekpopovic/aws-secrets-manager/main/brand/banner.png)]({BASE})

Install with `bundle add aws-secrets-manager` on Ruby 3.3 or later. Try the [offline quickstart]({WIKI}/Quickstart), then choose your integration.

[Ruby and Rack]({WIKI}/Application-guide#ruby-and-rack-startup) · [Rails]({WIKI}/Application-guide#rails) · [YAML]({WIKI}/Application-guide#yaml) · [Examples]({WIKI}/Application-guide#examples)

{wiki_nav}''')
    for key in PAGES:
        wiki_body = re.sub(r'^# [^\n]+\n+', '', source(key, True))
        (EXPORT / (slug(key) + '.md')).write_text(wiki_body.rstrip() + f'\n\n---\n\n[Website]({BASE}{link(key)}) · [Edit source]({REPO}/edit/main/{key}.md)\n')


def build():
    import markdown
    from pygments.formatters import HtmlFormatter

    export_wiki()
    OUT.mkdir(exist_ok=True)
    shutil.copytree('brand', OUT / 'brand', dirs_exist_ok=True)
    with ZipFile(OUT / 'brand-kit.zip', 'w', ZIP_DEFLATED) as kit:
        for asset in sorted(Path('brand').glob('*')):
            if asset.is_file():
                kit.write(asset)
        for asset in ['site/manrope.woff2', 'site/Manrope-LICENSE.txt', 'LICENSE.txt']:
            kit.write(asset)
    for file in ['style.css', 'app.js', 'manrope.woff2', 'Manrope-LICENSE.txt']:
        shutil.copy('site/' + file, OUT)
    (OUT / 'syntax.css').write_text(HtmlFormatter(style='friendly').get_style_defs('.codehilite'))
    home = Path('site/home.html').read_text().replace('@VERSION@', VERSION)
    (OUT / 'index.html').write_text(layout('Ruby, Rails and Rack', home))
    index = []
    for key, title in PAGES.items():
        md = markdown.Markdown(extensions=['fenced_code', 'tables', 'toc', 'codehilite', 'sane_lists'],
                               extension_configs={'codehilite': {'guess_lang': False}, 'toc': {'permalink': True}})
        body = md.convert(source(key, False))
        body = body.replace('<table>', '<div class="scroll"><table>').replace('</table>', '</table></div>')
        body = body.replace('[ ] ', '☐ ').replace('[x] ', '☑ ')
        sections = re.split(r'(?=<h[23] id=)', body)
        for section in sections:
            heading = re.match(r'<h[23] id="([^"]+)">([^<]+)', section)
            name = title + (' / ' + unescape(heading[2]).strip() if heading else '')
            target = link(key) + ('#' + heading[1] if heading else '')
            index.append([name, target, ' '.join(unescape(re.sub('<[^>]*>', '', section)).split())])
        content = f'''<div class="docs">{sidebar(key)}<article>
<div class="meta"><a href="{link(key, True)}">Wiki ↗</a><a href="{REPO}/edit/main/{key}.md">Edit source ↗</a></div>
{body}<hr><a href="api/">Browse the API →</a></article></div>'''
        (OUT / link(key)).write_text(layout(title, content, key))
    (OUT / 'search.json').write_text(json.dumps(index, ensure_ascii=False))
    integrate_api()
    (OUT / '.nojekyll').touch()


if __name__ == '__main__':
    build()
