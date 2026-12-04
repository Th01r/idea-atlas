#!/usr/bin/env bash
set -e
sudo apt-get update && sudo apt-get install -y unzip curl git xz-utils zip libglu1-mesa
git clone https://github.com/flutter/flutter.git -b stable --depth 1 $HOME/flutter
mkdir -p $HOME/android-sdk/cmdline-tools && cd /tmp
curl -o cmd.zip https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip
unzip -q cmd.zip -d $HOME/android-sdk/cmdline-tools
mv $HOME/android-sdk/cmdline-tools/cmdline-tools $HOME/android-sdk/cmdline-tools/latest
export ANDROID_HOME=$HOME/android-sdk
yes | $ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager --licenses
$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager "platform-tools" "platforms;android-34" "build-tools;34.0.0"
$HOME/flutter/bin/flutter config --android-sdk $ANDROID_HOME --no-analytics
echo 'export ANDROID_HOME=$HOME/android-sdk' >> ~/.bashrc
echo 'export PATH=$HOME/flutter/bin:$ANDROID_HOME/platform-tools:$PATH' >> ~/.bashrc