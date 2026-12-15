#!/usr/bin/env bash

export distro=$1
_ruby=$2
_test=$3
_release=$4
_pre=$5
_ghtok=$6

./tools/scripts/docker/setup-$distro.sh test

# Show some information about the system.
uname -a
locale
locale -a
cat /etc/os-release

if [ "$_ruby" == "system" ]; then
  # testing with system ruby

  ./tools/scripts/docker/setup-$distro-system-ruby.sh

else
  # testing with latest ruby

  ./tools/scripts/docker/setup-ruby-install-latest.sh "$_ruby"

fi

export __WXRUBY_RELEASE_VERSION=$_release
if [ "$_pre" == "1" ]; then
  export __WXRUBY_PRERELEASE="--pre"
else
  export __WXRUBY_PRERELEASE=""
fi
export GITHUB_TOKEN="$_ghtok"

if [ "$_test" == "1" ]; then

  ./tools/scripts/docker/test-wxruby3-release.sh --test

else

  ./tools/scripts/docker/test-wxruby3-release.sh

fi
