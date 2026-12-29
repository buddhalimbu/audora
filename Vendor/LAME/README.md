# LAME 3.100 (unmodified)

MP3 encoder library, from the official `lame_3.100.orig.tar.gz`
(SHA-256 `ddfe36cab873794038ae2c1210557ad34857a4b6bdc515785d1da9e175b1da1e`).

- `libmp3lame/` and `include/lame.h` are byte-for-byte the original files.
- `config.h` and `include/module.modulemap` were written for this project.
- License: GNU LGPL 2 or later, see `license/`. Project site: https://lame.sourceforge.io

It is built as its own dynamic framework (`LAMEEncoder.framework`) so it can be
replaced: swap the sources in this folder and run the build workflow again.
