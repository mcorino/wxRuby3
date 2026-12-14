#!/usr/bin/env bash

export distro=$1
ruby=$2

./tools/scripts/docker/setup-$distro.sh

# Show some information about the system.
uname -a
locale
locale -a
cat /etc/os-release

if [ "$ruby" == "system" ]; then
  # testing with system ruby

  ./tools/scripts/docker/setup-$distro-system-ruby.sh

  ./tools/scripts/docker/build-wxruby3.sh --binpkg 2>&1 | tee -a build-wxruby3.log

else
  # testing with latest ruby

  ./tools/scripts/docker/setup-ruby-install-latest.sh "$ruby"

  ./tools/scripts/docker/build-wxruby3.sh --latest --binpkg 2>&1 | tee -a build-wxruby3.log
fi
