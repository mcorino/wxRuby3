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

  ruby-install --system ruby -- --disable-install-rdoc --enable-shared
fi
