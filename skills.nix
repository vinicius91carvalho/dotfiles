{ config, lib, ... }:

let
  workingCopy = "${config.home.homeDirectory}/.dotfiles/skills";
  link = config.lib.file.mkOutOfStoreSymlink;
in
{
  home.file = {
    ".claude/skills".source = lib.mkDefault (link workingCopy);
  }
  // lib.listToAttrs (
    lib.concatMap (
      name:
      map (dir: lib.nameValuePair "${dir}/${name}" { source = link "${workingCopy}/${name}"; }) [
        ".codex/skills"
        ".gemini/config/skills"
      ]
    ) (builtins.attrNames (builtins.readDir ./skills))
  );
}
