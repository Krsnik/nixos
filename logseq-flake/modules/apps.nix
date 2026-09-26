# The two halves of the daily pipeline (../.woodpecker/nightly.yaml), as flake
# apps so their tools come from this flake's nixpkgs rather than whatever the
# runner has. Both run from the flake's root and need network; both work the
# same by hand.
{
  perSystem =
    { pkgs, ... }:
    let
      # Everything the update has to keep building. Android is left out on
      # purpose: its whole build is one fixed-output derivation, so re-resolving
      # its hash costs a full Gradle build plus an Android SDK every run. After
      # an upstream bump it fails with a hash mismatch until someone updates it.
      targets = [
        "logseq"
        "logseq-webapp-image"
        "logseq-sync-image"
        "logseq-publish-image"
      ];

      # Moves `logseq-src` to upstream's current `nightly` (and every other input
      # to its latest), then repairs everything that follows from the source:
      #
      # 1. ../gitlibs.json. tools.deps itself resolves the three deps.edn the
      #    builds read (the same three passes as _common.nix's clojureDeps), so
      #    transitive git deps are found without parsing any EDN.
      # 2. Every fixed-output hash. Build; for each "specified: X / got: Y"
      #    mismatch, replace X with Y wherever it is written; repeat until the
      #    build is clean. Several rounds, because a fetcher that consumes another
      #    (clojureDeps consumes the git libs) only reports once its input is
      #    right. This is safe only because every source-derived fetcher's name
      #    carries the rev (see _common.nix): a stale hash under an unchanged
      #    name would reuse the old output instead of reporting a mismatch.
      #
      # A failure that is not a hash mismatch — an upstream change that breaks a
      # substituteInPlace, a pin that is not source-derived (the OCaml CLI
      # libraries, the mldoc splice) — stops the script, as it should.
      update = pkgs.writeShellApplication {
        name = "logseq-update";
        runtimeInputs = with pkgs; [
          clojure
          git
          jq
          gnused
        ];
        text = ''
          flake="path:$PWD"
          nix flake update --flake "$flake"

          src=$(nix eval --raw --impure --expr "(builtins.getFlake \"$flake\").inputs.logseq-src.outPath")
          work=$(mktemp -d)
          trap 'rm -rf "$work"' EXIT
          cp -r "$src" "$work/src"
          chmod -R u+w "$work/src"
          export GITLIBS="$work/gitlibs"
          for dir in . deps/db-sync deps/publish; do
            (cd "$work/src/$dir" && clojure -Sdeps "{:mvn/local-repo \"$work/m2\"}" -P -M:cljs)
          done

          for checkout in "$GITLIBS"/libs/*/*/*/; do
            rev=$(basename "$checkout")
            lib=''${checkout#"$GITLIBS/libs/"}
            lib=''${lib%"/$rev/"}
            url=$(git -C "$checkout" config --get remote.origin.url)
            if [[ ! $url =~ github\.com[/:]([^/]+)/([^/]+)$ ]]; then
              echo "$lib: $url is not on GitHub; gitlibs.json only knows fetchFromGitHub" >&2
              exit 1
            fi
            owner=''${BASH_REMATCH[1]}
            repo=''${BASH_REMATCH[2]%.git}
            hash=$(nix flake prefetch --json "github:$owner/$repo/$rev" | jq -r .hash)
            jq -n --arg lib "$lib" --arg owner "$owner" --arg repo "$repo" --arg rev "$rev" --arg hash "$hash" \
              '$ARGS.named'
          done | jq -s 'sort_by(.lib)' > gitlibs.json

          log="$work/build.log"
          for _ in $(seq 10); do
            if nix build --no-link --keep-going ${
              pkgs.lib.concatMapStringsSep " " (t: ''"$flake#${t}"'') targets
            } 2> >(tee "$log" >&2); then
              exit 0
            fi
            mismatches=$(awk '$1 == "specified:" { old = $2 } $1 == "got:" { print old, $2 }' "$log")
            if [ -z "$mismatches" ]; then
              cat "$log" >&2
              exit 1
            fi
            while read -r old new; do
              if ! grep -rqF -- "$old" modules; then
                echo "hash mismatch on $old, which is not pinned in modules/" >&2
                exit 1
              fi
              echo "$old -> $new"
              grep -rlF -- "$old" modules | xargs sed -i "s|$old|$new|g"
            done <<< "$mismatches"
          done
          echo "hashes still mismatching after 10 rounds" >&2
          exit 1
        '';
      };

      # Pushes the three images to $REGISTRY (e.g. git.krsnik.at/kristian) as
      # :latest, :<upstream commit> and — when upstream tagged that commit with a
      # version — :<version>. Credentials come from REGISTRY_USER and
      # REGISTRY_PASSWORD.
      push-images = pkgs.writeShellApplication {
        name = "logseq-push-images";
        runtimeInputs = with pkgs; [
          git
          jq
          skopeo
        ];
        text = ''
          flake="path:$PWD"
          rev=$(jq -r '.nodes["logseq-src"].locked.rev' flake.lock)

          # Upstream's release tags are bare versions (2.0.1); `nightly` is the
          # moving tag this flake follows, so it never counts, and neither do
          # old ones like 0.5.0+nightly.20211129 (`+` is not valid in an image
          # tag). Annotated tags
          # point at a tag object; the peeled ^{} line carries the commit.
          mapfile -t versions < <(git ls-remote --tags https://github.com/logseq/logseq \
            | awk -v rev="$rev" '$1 == rev { sub("refs/tags/", "", $2); sub("\\^\\{\\}$", "", $2); print $2 }' \
            | grep -E '^[0-9]+\.[0-9][A-Za-z0-9_.-]*$' | sort -u || true)

          for image in logseq-webapp logseq-sync logseq-publish; do
            archive=$(nix build --no-link --print-out-paths "$flake#$image-image")
            for tag in latest "''${rev:0:7}" "''${versions[@]}"; do
              echo "$REGISTRY/$image:$tag"
              skopeo --insecure-policy copy --dest-creds "$REGISTRY_USER:$REGISTRY_PASSWORD" \
                "docker-archive:$archive" "docker://$REGISTRY/$image:$tag"
            done
          done
        '';
      };
    in
    {
      apps = {
        update.program = pkgs.lib.getExe update;
        push-images.program = pkgs.lib.getExe push-images;
      };
    };
}
