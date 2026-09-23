# Logseq Linux CLient

## Goal

I have packaged Logseq for Linux with Nix at ./modules/packages/

It builds but has several problems that need to be fixed:

1. It must be *pure*. (outputHash is unstable)

1. It must have configurable identity provider (I want to switch to my self-hosted keycloak later)

1. I should to have overridable default sync and publish endpoints

1. The app should perform as far as in our control.

1. While the app icon is visible in the app picker menu it is not visible in the open apps taskbar. Resolve this bug.

1. Get rid of the following evaluation warning:

   ```txt
   evaluation warning: getExe: Package "clojure-1.12.5.1645" does not have the meta.mainProgram attribute. We'll assume that the main program has the same name for now, but this behavior is deprecated, because it leads to surprising errors when the assumption does not hold. If the package has a main program, please set `meta.mainProgram` in its definition to make this warning go away. Otherwise, if the package does not have a main program, or if you don't control its definition, use getExe' to specify the name to the program, such as lib.getExe' foo "bar".
   ```

1. When starting I get this warning. Is that okay?

   ```txt
   [305004:0920/221716.230092:ERROR:ui/ozone/platform/wayland/gpu/wayland_surface_factory.cc:252] '--ozone-platform=wayland' is not compatible with Vulkan. Consider switching to '--ozone-platform=x11' or disabling Vulkan
   ```

## Resources

The source code (for revision 2.0.1) can be found in ./logseq

## Notes

Use `nix build path:.#logseq` to verify your progress.
Create a memory of the insights/workarounds you encounter.
Document non-obvious parts via an inline comment.
After you git a working state create a git commit on a feature branch (`feature-logseq`) and re-evaluate the current state and workarounds and see what can be simplified/dropped.
