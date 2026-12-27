{
  config,
  pkgs,
  lib,
  sops-nix,
  ...
}:

let
  pinentry = if pkgs.stdenv.hostPlatform.isDarwin then pkgs.pinentry_mac else pkgs.pinentry-qt;
  isLinux = pkgs.stdenv.hostPlatform.isLinux;
  gnupgHome = "${config.xdg.dataHome}/gnupg";
  keyId = "5F9DFF499091DE14";

  # macOS keeps the passphrase in the Keychain through pinentry-mac; Linux has no equivalent,
  # so the passphrase sops already deploys is preloaded into gpg-agent at login.
  presetPassphrase = pkgs.writeShellScript "gpg-preset-passphrase" ''
    set -euo pipefail
    export PATH=${
      lib.makeBinPath [
        pkgs.gnupg
        pkgs.gawk
      ]
    }
    passphrase_file="$GNUPGHOME/passphrase.txt"
    [ -r "$passphrase_file" ] || exit 0
    gpg-connect-agent reloadagent /bye
    gpg --batch --with-colons --with-keygrip --list-secret-keys ${keyId} \
      | awk -F: '$1 == "grp" { print $10 }' \
      | while read -r keygrip; do
          ${pkgs.gnupg}/libexec/gpg-preset-passphrase --preset "$keygrip" < "$passphrase_file"
        done
  '';
in
{
  programs.gpg = {
    enable = true;
    homedir = gnupgHome;
  };

  home.packages = [
    pinentry
    pkgs.gnupg
  ];

  # Outside the graphical session pinentry falls back to a terminal prompt, which needs the tty.
  programs.zsh.initContent = lib.mkIf isLinux "export GPG_TTY=$(tty)";

  home.file."${gnupgHome}/gpg-agent.conf".text = ''
    enable-ssh-support
    pinentry-program ${pinentry}/bin/${pinentry.pname}
  ''
  + lib.optionalString isLinux ''
    allow-preset-passphrase
    default-cache-ttl 34560000
    max-cache-ttl 34560000
  '';

  systemd.user.services.gpg-preset-passphrase = lib.mkIf isLinux {
    Unit = {
      Description = "Preload the GPG passphrase into gpg-agent";
      After = [ "sops-nix.service" ];
    };
    Service = {
      Type = "oneshot";
      Environment = [ "GNUPGHOME=${gnupgHome}" ];
      ExecStart = "${presetPassphrase}";
    };
    Install.WantedBy = [ "default.target" ];
  };

  sops = {
    age.keyFile = "${config.home.homeDirectory}/.config/sops/age/keys.txt";

    secrets.gpg_private_key = {
      sopsFile = ../secrets/gpg.yaml;
      path = "${gnupgHome}/private.key";
    };

    secrets.gpg_passphrase = {
      sopsFile = ../secrets/gpg.yaml;
      path = "${gnupgHome}/passphrase.txt";
    };
  };
}
