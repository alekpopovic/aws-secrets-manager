from pathlib import Path
from tempfile import TemporaryDirectory
from unittest import TestCase, main

from sync_wiki import sync


class WikiSyncTest(TestCase):
    def setUp(self):
        root = TemporaryDirectory()
        self.addCleanup(root.cleanup)
        self.export = Path(root.name) / 'export'
        self.wiki = Path(root.name) / 'wiki'
        self.export.mkdir()
        self.wiki.mkdir()
        (self.export / 'Home.md').write_text('Home')
        (self.export / 'Guide.md').write_text('Guide')
        sync(self.export, self.wiki)

    def test_updates_only_generated_pages_and_is_repeatable(self):
        (self.wiki / 'Notes.md').write_text('Manual')
        (self.export / 'Guide.md').write_text('Updated')
        sync(self.export, self.wiki)
        sync(self.export, self.wiki)
        self.assertEqual((self.wiki / 'Guide.md').read_text(), 'Updated')
        self.assertEqual((self.wiki / 'Notes.md').read_text(), 'Manual')

    def test_conflicts_abort_before_any_write(self):
        (self.export / 'Guide.md').write_text('Updated')
        (self.wiki / 'Home.md').write_text('Human edit')
        with self.assertRaises(SystemExit):
            sync(self.export, self.wiki)
        self.assertEqual((self.wiki / 'Guide.md').read_text(), 'Guide')
        self.assertEqual((self.wiki / 'Home.md').read_text(), 'Human edit')

    def test_does_not_restore_a_manual_deletion(self):
        (self.wiki / 'Home.md').unlink()
        with self.assertRaises(SystemExit):
            sync(self.export, self.wiki)


if __name__ == '__main__':
    main()
