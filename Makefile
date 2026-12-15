PREFIX ?= /usr/local
DESTDIR ?=

.PHONY: install uninstall test

install:
	install -Dm755 bin/day "$(DESTDIR)$(PREFIX)/bin/day"
	install -Dm644 lib/engine.awk "$(DESTDIR)$(PREFIX)/share/day/lib/engine.awk"
	install -Dm644 lib/export.awk "$(DESTDIR)$(PREFIX)/share/day/lib/export.awk"
	install -Dm644 presets/default_schedule.tsv "$(DESTDIR)$(PREFIX)/share/day/presets/default_schedule.tsv"
	install -Dm644 shell/day.zsh "$(DESTDIR)$(PREFIX)/share/day/shell/day.zsh"
	install -Dm644 shell/day.bash "$(DESTDIR)$(PREFIX)/share/day/shell/day.bash"
	install -Dm644 completions/_day "$(DESTDIR)$(PREFIX)/share/zsh/site-functions/_day"
	install -Dm644 README.md "$(DESTDIR)$(PREFIX)/share/doc/day/README.md"
	install -Dm644 docs/USAGE.md "$(DESTDIR)$(PREFIX)/share/doc/day/USAGE.md"
	install -Dm644 LICENSE "$(DESTDIR)$(PREFIX)/share/licenses/day/LICENSE"

uninstall:
	rm -f "$(DESTDIR)$(PREFIX)/bin/day"
	rm -f "$(DESTDIR)$(PREFIX)/share/zsh/site-functions/_day"
	rm -rf "$(DESTDIR)$(PREFIX)/share/day"
	rm -rf "$(DESTDIR)$(PREFIX)/share/doc/day"
	rm -rf "$(DESTDIR)$(PREFIX)/share/licenses/day"

test:
	zsh tests/run_tests.sh
	bash tests/run_tests.sh

