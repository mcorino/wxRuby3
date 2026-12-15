#!/usr/bin/env bash

export distro=$1
_ruby=$2

export WXRUBY_TEST_EXCLUDE='test_intl:test_media_ctrl'

./tools/scripts/docker/setup-$distro.sh test

# Show some information about the system.
uname -a
locale
locale -a
cat /etc/os-release

if [ "$_ruby" == "system" ]; then
  # testing with system ruby

  ./tools/scripts/docker/setup-$distro-system-ruby.sh

  ./tools/scripts/docker/build-wxruby3.sh 2>&1 | tee -a build-wxruby3.log

  ./tools/scripts/docker/test-wxruby3.sh

else
  # testing with latest ruby

  ./tools/scripts/docker/setup-ruby-install-latest.sh "$_ruby"

  ./tools/scripts/docker/build-wxruby3.sh --latest 2>&1 | tee -a build-wxruby3.log

  ./tools/scripts/docker/test-wxruby3.sh
fi
