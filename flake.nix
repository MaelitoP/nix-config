{
  description = "maelito's config";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixpkgs-unstable";

    # cargo-watch fails to link on newer nixpkgs (cctools ld crashes on
    # mac-notification-sys, aarch64-darwin). Pin it to the last rev that builds.
    # https://github.com/NixOS/nixpkgs/issues/226031
    nixpkgs-cargo-watch.url = "github:nixos/nixpkgs/d99b013d5d1931ad77fe3912ed218170dec5d9a4";

    # Nixpkgs 26.11 dropped x86_64-darwin (including from lib.platforms.darwin,
    # which home-manager and nix-darwin consult), so the Intel host needs the
    # whole stack on the 26.05 branches, security-fixed until the end of 2026.
    nixpkgs-x86.url = "github:nixos/nixpkgs/nixpkgs-26.05-darwin";
    home-manager-x86 = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs-x86";
    };
    nix-darwin-x86 = {
      url = "github:LnL7/nix-darwin/nix-darwin-26.05";
      inputs.nixpkgs.follows = "nixpkgs-x86";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-darwin = {
      url = "github:LnL7/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nvim-config.url = "github:MaelitoP/nvim-config";
    emacs-config.url = "github:MaelitoP/emacs-config";
    scwx = {
      url = "github:MaelitoP/scwx";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    scwx-x86 = {
      url = "github:MaelitoP/scwx";
      inputs.nixpkgs.follows = "nixpkgs-x86";
    };
    cairn = {
      url = "github:MaelitoP/cairn";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    cairn-x86 = {
      url = "github:MaelitoP/cairn";
      inputs.nixpkgs.follows = "nixpkgs-x86";
    };
    catppuccin.url = "github:catppuccin/nix";
    # Later revs evaluate their own nixpkgs, which dropped x86_64-darwin, and
    # their whiskers needs a newer rustc than 26.05's. Last rev that evaluates.
    catppuccin-x86.url = "github:catppuccin/nix/96799f24cf1366fe88e1293c3d27521a8f2129cf";

    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{
      self,
      nixpkgs,
      nix-darwin,
      home-manager,
      sops-nix,
      catppuccin,
      ...
    }:
    let
      pkgsFor =
        nixpkgs: system:
        import nixpkgs {
          inherit system;
          config.allowUnfree = true;
          overlays = [
            (final: prev: {
              cargo-watch = inputs.nixpkgs-cargo-watch.legacyPackages.${system}.cargo-watch;
            })
          ];
        };

      homeManagerConfig = {
        home-manager.backupFileExtension = "bak";
        home-manager.useGlobalPkgs = true;
        home-manager.useUserPackages = true;
        home-manager.users.maelito.imports = [
          sops-nix.homeManagerModules.sops
          ./modules
          inputs.nvim-config.homeManagerModules.nvim-config
          inputs.emacs-config.homeManagerModules.emacs-config
        ];
      };

      mkDarwinConfig =
        {
          system,
          hostname,
          hostModule,
          nixpkgs ? inputs.nixpkgs,
          home-manager ? inputs.home-manager,
          nix-darwin ? inputs.nix-darwin,
          scwx ? inputs.scwx,
          cairn ? inputs.cairn,
          catppuccin ? inputs.catppuccin,
        }:
        nix-darwin.lib.darwinSystem {
          inherit system;

          modules = [
            { nixpkgs.pkgs = pkgsFor nixpkgs system; }
            sops-nix.darwinModules.sops
            hostModule
            home-manager.darwinModules.home-manager
            homeManagerConfig
            {
              home-manager.users.maelito = {
                imports = [
                  inputs.scwx.homeManagerModules.scwx
                  inputs.cairn.homeManagerModules.default
                  catppuccin.homeModules.catppuccin
                ];
                # The module's default package evaluates the scwx flake's own
                # nixpkgs, which has dropped x86_64-darwin; each host must pin
                # the package to its nixpkgs generation.
                programs.scwx.package = scwx.packages.${system}.default;
                programs.cairn.package = cairn.packages.${system}.default;
              };
            }
          ];
        };

      mkNixosConfig =
        { system, hostModule }:
        nixpkgs.lib.nixosSystem {
          modules = [
            { nixpkgs.pkgs = pkgsFor nixpkgs system; }
            inputs.disko.nixosModules.disko
            inputs.lanzaboote.nixosModules.lanzaboote
            hostModule
            home-manager.nixosModules.home-manager
            homeManagerConfig
            { home-manager.users.maelito.imports = [ catppuccin.homeModules.catppuccin ]; }
          ];
        };
    in
    {
      darwinConfigurations = {
        maelito-arm = mkDarwinConfig {
          system = "aarch64-darwin";
          hostname = "maelito-arm";
          hostModule = ./hosts/maelito-arm.nix;
        };

        maelito-x86 = mkDarwinConfig {
          system = "x86_64-darwin";
          hostname = "maelito-x86";
          hostModule = ./hosts/maelito-x86.nix;
          nixpkgs = inputs.nixpkgs-x86;
          home-manager = inputs.home-manager-x86;
          nix-darwin = inputs.nix-darwin-x86;
          scwx = inputs.scwx-x86;
          cairn = inputs.cairn-x86;
          catppuccin = inputs.catppuccin-x86;
        };
      };

      nixosConfigurations.maelito-desktop = mkNixosConfig {
        system = "x86_64-linux";
        hostModule = ./hosts/maelito-desktop;
      };
    };
}
