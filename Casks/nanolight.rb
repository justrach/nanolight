cask "nanolight" do
  version "0.2.20"
  sha256 "b8b33b9daed98bc3340ee8c24de4cd02d9c724cc5198db726dfc811cc57de5ce"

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
