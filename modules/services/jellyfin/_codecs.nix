# codec names jellyfin matches that nixpkgs doesn't offer. nixpkgs' mpeg2 is written to encoding.xml
# as is, and jellyfin only looks for mpeg2video
# TODO: remove once the nixpkgs module has both
{lib, ...}: {
  options.services.jellyfin.transcoding.hardwareDecodingCodecs = lib.mkOption {
    type = lib.types.submodule {
      options = {
        mpeg2video = lib.mkEnableOption "hardware decoding for mpeg2";
        mpeg4 = lib.mkEnableOption "hardware decoding for mpeg4 part 2 (divx, xvid)";
      };
    };
  };
}
