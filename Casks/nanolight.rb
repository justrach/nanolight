cask "nanolight" do
  version "0.2.23"
  sha256 "62eb7a6887fcd7c391fa2d43101f71a6a3dd1ca0743486c1a667711a2129ac6c"

  url "https://github.com/justrach/nanolight/releases/download/v#{version}/nanolight-macos-arm64.dmg"
  name "Nanolight"
  desc "Keyboard launcher for apps, math, search and Raycast extensions"
  homepage "https://github.com/justrach/nanolight"

  livecheck do
    url :url
    strategy :github_latest
  end

  # The app updates itself; brew only installs it the first time.
  auto_updates true
  depends_on arch: :arm64
  depends_on macos: :tahoe

  app "Nanolight.app"
end
