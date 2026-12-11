#!/bin/zsh
# copy screenshots, web-size recordings and the code into web/, and rebuild the download zip
set -e
R=${0:A:h}
mkdir -p $R/web/assets/screenshots $R/web/performances
cp $R/code/shots/*.png $R/web/assets/screenshots/
rm -f $R/web/performances/*
cp $R/code/performances/*.m4a $R/web/performances/
rm -rf $R/web/code; mkdir -p $R/web/code/sets $R/web/code/tools
cp $R/code/*.ck $R/code/README.md $R/web/code/; cp $R/code/sets/*.txt $R/web/code/sets/; cp $R/code/tools/*.swift $R/web/code/tools/
mkdir -p $R/web/code/mockups; cp $R/code/mockups/sketches.ck $R/web/code/mockups/
T=$(mktemp -d); mkdir -p $T/nine-lives/sets $T/nine-lives/shots $T/nine-lives/tools
cp $R/code/*.ck $R/code/README.md $R/web/manual.html $T/nine-lives/; cp $R/code/sets/*.txt $T/nine-lives/sets/; cp $R/code/tools/*.swift $T/nine-lives/tools/
mkdir -p $T/nine-lives/mockups; cp $R/code/mockups/sketches.ck $T/nine-lives/mockups/
(cd $T && rm -f $R/web/nine-lives-code.zip && zip -qr $R/web/nine-lives-code.zip nine-lives)
rm -rf $T
