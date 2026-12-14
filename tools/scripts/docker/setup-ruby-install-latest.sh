#!/usr/bin/env bash

if [ "$distro" == "macosx" ]; then
  brew install ruby
else
  if [ "$distro" == "arch" ]; then
    pacman -S --noconfirm core/bison
  elif [ "$distro" == "manjaro" ]; then
    pamac install --no-confirm bison
  fi

  cd ruby-install
  make install
  cd ..

  if [ "$1" == "latest" ] || [ "$1" == "" ]; then
    echo "Building latest ruby"
    ruby-install --system ruby -- --disable-install-rdoc --enable-shared
  else
    echo "Building Ruby v$1"
    ruby-install --system ruby "$1" -- --disable-install-rdoc --enable-shared
  fi

fi
