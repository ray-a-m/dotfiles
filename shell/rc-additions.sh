# Force Firefox to use native Wayland when launched from a shell.
# Hyprland's envs.conf already sets this for keybind-launched apps; this
# covers the terminal-launch case.
export MOZ_ENABLE_WAYLAND=1

# Default browser for tools that consult $BROWSER (some CLIs, email/PWA
# clients) instead of xdg-open. xdg-mime already routes http/https to
# firefox.desktop; this closes the env-var fallback path.
export BROWSER=firefox

# Route omarchy-capture-screenshot output into a Screenshots/ subdir so
# the parent ~/Pictures/ stays available for other images. The script
# auto-creates the dir if missing.
export OMARCHY_SCREENSHOT_DIR="$HOME/Pictures/Screenshots"

# Point TeX at the dotfiles-tracked texmf tree instead of the default
# ~/texmf location. Keeps every package (currently maungstyle.sty) in
# version control without a per-machine symlink-scaffolding step.
# install.sh runs mktexlsr against this path on each install to refresh
# the gitignored ls-R cache.
export TEXMFHOME="$HOME/code/dotfiles/texmf"

# Per-machine secrets (API keys, etc.) — never tracked in dotfiles. Create
# ~/.config/secrets.env with `export FOO=bar` lines, chmod 600. Sourced
# silently if present; absent on machines where it's not needed.
[ -f "$HOME/.config/secrets.env" ] && source "$HOME/.config/secrets.env"

# Scholarship shortcuts
alias scholarship="cd ~/scholarship"
alias wip="cd ~/scholarship/research-wip"
alias pub="cd ~/scholarship/research-public"
alias dots="cd ~/code/dotfiles"

# eza — modern ls. Dir-first sorting matches muscle memory; ll/la add
# git-status columns so dirty subdirs surface while cd-hopping between
# paper folders. `l` is a plain ls-lite for quick scans. Guarded so
# fresh machines without eza fall through to coreutils ls until eza
# is installed (install.sh's Arch pacman line pulls it in for Arch).
if command -v eza >/dev/null 2>&1; then
    alias ls='eza --group-directories-first'
    alias l='eza'
    alias ll='eza -l --git --group-directories-first'
    alias la='eza -la --git --group-directories-first'
    alias lt='eza --tree --level=2 --group-directories-first'
fi

# Regenerate a document's .tex build artifacts (body + driver) from its org
# source where one exists — org is the authoring surface for everything in
# research-wip; the .tex are gitignored artifacts.  emacs -Q on purpose: no
# daemon dependency, no init.el -- the export module + the shared
# org-paper.setup carry everything the batch path needs.
# Pull every multi-homed repo on this laptop: the config layer
# (dotfiles, dotfiles-private, homelab) plus the two-writer publish
# repos (website, research-public). ff-only and quiet -- one line per
# repo that actually moved or failed, nothing for the common case.
# Two repos are absent on purpose. research-wip: its laptop tree is
# Syncthing-synced and the services cron owns its git. emacs: its
# runtime/ is a send-only Syncthing folder from this laptop to the
# other machines, so they take the config the moment it is saved here;
# the git repo is that config's history, not its distribution, and no
# other machine writes to origin. A pull there had nothing to bring and
# refused anyway whenever the tree was dirty (the dictionary, work in
# progress) -- the standing "emacs -- pull failed" line (2026-10-25).
# Two failure classes printed a line here on most mornings, and neither
# was a divergence (2026-11-04). A dirty tree: every repo has
# pull.rebase set, and git refuses to rebase over unstaged changes even
# for a fast-forward, so --autostash parks them around the pull and
# restores them, as Claude's own SessionStart hook has since
# 2026-08-27. No network: on campus the laptop roams between access
# points, and a session often starts inside the seconds a
# re-association takes, so the pulls first wait for GitHub to answer,
# up to about twenty seconds, and when it never does they say so once
# instead of six times. A pull that still fails prints git's own error
# line, not a guess at the reason.
# What a pull can hide, each with a line of its own (2026-12-23): an
# uncommitted edit that conflicts with the update, commits that were never
# pushed, and pulled files that do nothing until install.sh runs.
# NOTE: a pulled dotfiles change is on disk but not reloaded (Emacs
# daemon, hypr) -- reload deliberately. The aspell dictionary commits
# and pushes itself first (shell/dict-commit.sh): it is a tracked file
# that ordinary use rewrites, and a commit keeps the history honest.
# The pull ends in Claude, told through RM_CONFIG_PULLED that the
# config layer is fresh so its SessionStart hook does not pull
# dotfiles-private a second time. `auto' is the only way this laptop
# starts a session, so no session runs on a stale config layer.
# Arguments pass through, so `auto --resume' works. Claude exits back
# to this shell.
auto() {
  local r tmp i n
  local -a repos
  repos=("$HOME/code/dotfiles" "$HOME/code/dotfiles-private"
         "$HOME/code/homelab" "$HOME/scholarship/website"
         "$HOME/scholarship/research-public"
         "$HOME/projects/philwebring")
  # The personal dictionary rewrites itself as words are taken: commit
  # it now, which catches a word taken while the laptop was offline.
  "$HOME/code/dotfiles/shell/dict-commit.sh"
  if _auto_github_up; then
    # The pulls run side by side (about 0.6s for six, against 2.6s one
    # after another, 2026-12-23). Each writes its lines to a file of its
    # own and the files print in list order, so the output reads the same
    # as it did. The subshell keeps the job notices of an interactive
    # shell off the screen. No temp dir: pull one after another instead.
    if tmp=$(mktemp -d 2>/dev/null); then
      (
        i=0
        for r in "${repos[@]}"; do
          i=$((i + 1))
          [ -d "$r/.git" ] || continue
          _auto_pull_one "$r" >"$tmp/$i" 2>&1 &
        done
        wait
      )
      n=${#repos[@]}
      i=0
      while [ "$i" -lt "$n" ]; do
        i=$((i + 1))
        [ -s "$tmp/$i" ] && cat "$tmp/$i"
      done
      rm -rf "$tmp"
    else
      for r in "${repos[@]}"; do
        [ -d "$r/.git" ] || continue
        _auto_pull_one "$r"
      done
    fi
  else
    echo "auto: GitHub unreachable — nothing pulled"
  fi
  # Commits that exist only on this laptop. It is not a home for anything
  # long-term, so say so, once per repo. Local, so it runs offline too.
  # emacs is here although it is not pulled: it is where work most often
  # waits.
  for r in "${repos[@]}" "$HOME/code/emacs"; do
    [ -d "$r/.git" ] || continue
    n=$(git -C "$r" rev-list --count '@{u}..HEAD' 2>/dev/null) || continue
    [ "${n:-0}" -gt 0 ] && echo "auto: $(basename "$r") — $n commit(s) not pushed"
  done
  RM_CONFIG_PULLED=1 claude "$@"
}

# One repo's pull, and the lines `auto' prints for it. Nothing for the
# common case, a repo that did not move.
_auto_pull_one() {
  local r="$1" name before err unmerged changed
  name=$(basename "$r")
  before=$(git -C "$r" rev-parse HEAD 2>/dev/null)
  # No terminal prompt: with an expired login git would wait for a user
  # name it cannot show, and each repo would sit out its whole timeout.
  # This way the pull fails at once and git's reason is printed.
  if ! err=$(GIT_TERMINAL_PROMPT=0 timeout 20 git -C "$r" pull --ff-only --autostash -q 2>&1 >/dev/null); then
    # git's own reason, its fatal/error line; none means nothing
    # came back before the timeout.
    err=$(printf '%s\n' "$err" | sed -nE 's/^(fatal|error): //p' | head -n1)
    echo "auto: $name — pull failed: ${err:-timed out}"
    return
  fi
  [ "$before" = "$(git -C "$r" rev-parse HEAD 2>/dev/null)" ] && return
  echo "auto: $name updated"
  # --autostash puts an uncommitted change back after the pull. When the
  # pull changed the same lines, that conflicts, and git still exits 0:
  # the file is left with conflict markers in it and the change stays in
  # the stash. Unmerged paths are the sign, whatever the language of
  # git's message.
  unmerged=$(git -C "$r" diff --name-only --diff-filter=U 2>/dev/null | paste -sd' ' -)
  if [ -n "$unmerged" ]; then
    echo "auto: $name — YOUR UNCOMMITTED EDIT CONFLICTS with the update: $unmerged"
    echo "auto: $name — the file holds conflict markers; your version is in 'git stash' (autostash)"
  fi
  # The installers link files one by one and copy a few, so some pulled
  # changes do nothing until install.sh runs: a file that came or went,
  # the installers themselves, and the directories that are copied.
  case $name in
    dotfiles|dotfiles-private)
      changed=$( { git -C "$r" diff --name-only --diff-filter=AD "$before" HEAD
                   git -C "$r" diff --name-only "$before" HEAD |
                     grep -E '^(install\.sh|systemd/|keyd/|udev/|fonts/|bin/|omarchy/shell\.)'
                 } 2>/dev/null | sort -u | grep -c . )
      [ "${changed:-0}" -gt 0 ] &&
        echo "auto: $name — $changed pulled file(s) need ~/code/dotfiles/install.sh to take effect"
      ;;
  esac
}

# True once GitHub answers an unauthenticated ls-remote of the public
# dotfiles repo; four tries, three seconds apart, so a WiFi
# re-association in progress gets to finish. False after about twenty
# seconds without an answer.
_auto_github_up() {
  local tries=0
  until GIT_TERMINAL_PROMPT=0 timeout 4 git ls-remote -q --exit-code \
          https://github.com/ray-a-m/dotfiles.git HEAD >/dev/null 2>&1; do
    tries=$((tries + 1))
    [ "$tries" -ge 4 ] && return 1
    sleep 3
  done
  return 0
}

# Attach to the ai LXC's tmux session over the LAN or the mesh. On
# first creation the session pulls the config layer and starts Claude
# (shell/ai-session.sh); on reattach it just attaches -- Claude's own
# SessionStart hook keeps the Claude layer fresh from there. The
# session survives a closed lid or terminal; claude --resume survives
# the process. Run from a plain kitty window, not from inside a local
# tmux (nested tmux prefix pain).
serverauto() {
  ssh -t ai 'tmux new-session -A -s main "$HOME/code/dotfiles/shell/ai-session.sh"'
}

_org_export_body() {
  local org="$1"
  [[ -f "$org" ]] || return 0
  command emacs -Q --batch \
    -l "$HOME/.config/emacs/runtime/lisp/org-paper-export.el" \
    --eval "(rm/org-paper-export-file \"$org\")"
}

# Regenerate a website page's HTML into research-public from its org
# source.  Same shape as _org_export_body: emacs -Q, no daemon.  The
# export module ships with an empty list of sites; the rm-site module
# fills it, so the batch path loads that module too.  Without it every
# page fails with "Not a website page".
_org_export_site() {
  local org="$1" rt="$HOME/.config/emacs/runtime"
  [[ -f "$org" ]] || return 0
  command emacs -Q --batch \
    -L "$rt/modules" -L "$rt/lisp" \
    -l "$rt/lisp/org-site-export.el" -l rm-site \
    --eval "(rm/org-site-export-file \"$org\")"
}

# Build a research-wip doc and publish its PDF to research-public, or
# rebuild and deploy one of the two org-authored sites (`publish site`
# for raymondmaung.com, `publish ring` for philwebring.org).
# Usage: publish cv | publish dissertation | publish site | publish ring
#        | publish <paper-name>
# Take whatever the other box pushed before generating output.  Both
# research-public and the website sources are committed from this laptop
# AND from the `ai' LXC (which owns `publish site'), so a publish that
# only pushes will diverge.  --rebase keeps the history linear;
# --autostash tolerates a dirty tree.  An unreachable remote is a note,
# the same as the staging rsync below -- a divergence that will not
# rebase is fatal, because the push after it would fail anyway.
_pub_pull() {
  local repo="$1"
  [[ -d "$repo/.git" ]] || return 0
  if ! git -C "$repo" fetch -q 2>/dev/null; then
    echo "publish: note — cannot reach $(basename "$repo")'s remote, using the local tree"
    return 0
  fi
  if ! git -C "$repo" pull --rebase --autostash -q; then
    echo "publish: $(basename "$repo") diverged and will not rebase cleanly — resolve it there, then retry"
    return 1
  fi
}

# The homelab copies and provenance tags are deliberately non-fatal while
# GitHub remains the public destination. Keep that distinction, but end a
# successful local/GitHub publish with one unmistakable summary when a
# server-side step did not run.
_publish_server_warning() {
  local skipped="$1"
  [[ -z "$skipped" ]] && return 0
  echo "publish: WARNING — local/GitHub publish completed; server steps skipped: $skipped"
}

publish() {
  local name="$1"
  if [[ -z "$name" ]]; then
    echo "usage: publish <doc>"
    return 1
  fi
  local src_dir tex_name dest_pdf
  case "$name" in
    cv)
      src_dir="$HOME/scholarship/research-wip/documents/cv"
      tex_name="maung_cv.tex"
      dest_pdf="$HOME/scholarship/research-public/maung_cv.pdf"
      ;;
    dissertation)
      src_dir="$HOME/scholarship/research-wip/documents/dissertation"
      tex_name="dissertation.tex"
      dest_pdf="$HOME/scholarship/research-public/documents/dissertation/dissertation.pdf"
      ;;
    site)
      # The whole website: re-export every page (so template/nav/css
      # changes propagate everywhere), refresh the shared assets, push.
      # GitHub Pages serves research-public, so the push IS the deploy.
      # `site` is a reserved name, like cv/dissertation -- a paper
      # directory cannot use it.
      local site_src="$HOME/scholarship/website"
      local site_dest="$HOME/scholarship/research-public"
      if [[ ! -d "$site_src" ]]; then
        echo "publish: no website sources at $site_src"
        return 1
      fi
      (
        set -e
        local server_steps_skipped=""
        _pub_pull "$site_dest"
        _pub_pull "$site_src"
        # Pages only -- shared/ is config.  Each page is git-added by its
        # derived output path (mirrors rm/org-site--output-file), so the
        # commit stays scoped to what this publish generated.
        find "$site_src" -name '*.org' -not -path '*/shared/*' | sort |
          while IFS= read -r org; do
            _org_export_site "$org" || exit 1
            rel="${org#"$site_src"/}"
            sans="${rel%.org}"
            if [[ "$sans" == about ]]; then   # rm/org-site-home-page
              out="index.html"
            else
              out="$sans/index.html"
            fi
            git -C "$site_dest" add -- "$out"
          done
        # The stylesheet is NOT copied here: the exporter writes it under
        # its content-hashed name (style.<hash>.css) and drops the
        # previous one, so the pages and the file they name can never
        # drift apart.  The pathspec stages the new name and the old
        # one's deletion together.
        mkdir -p "$site_dest/fonts"
        cp "$site_src/shared/fonts/"*.woff2 "$site_dest/fonts/"
        touch "$site_dest/.nojekyll"    # no Jekyll pass -- pure static
        cd "$site_dest"
        git add -A -- 'style*.css' fonts .nojekyll
        git diff --cached --quiet || { git commit -m "." && git push; }
        # Provenance, same as the documents: tag the website source this
        # deploy was built from.  The sources auto-commit first so the tag
        # always marks the exact built state -- website only; research-wip
        # stays hand-committed (M-SPC g) and keeps its dirty-tree warning.
        # Same-day republish moves the tag.
        git -C "$site_src" add -A
        git -C "$site_src" diff --cached --quiet ||
          git -C "$site_src" commit -m "publish site"
        git -C "$site_src" push
        tag="site-$(date +%F)"
        git -C "$site_src" tag -f "$tag"
        git -C "$site_src" push --force origin "refs/tags/$tag"
        # Second destination, same bytes: the homelab, over Netbird, the
        # way `publish ring' deploys.  Caddy serves this at
        # lab.raymondmaung.com while the real name stays on GitHub Pages
        # (homelab/WEBSITE-MIGRATION.md).  Copying research-public rather
        # than re-exporting is deliberate -- the staged site is then the
        # same tree GitHub serves, so any difference between the two is a
        # difference in HOSTING, which is the only thing being tested.
        #
        # Non-fatal, and it must stay that way until the apex moves: the
        # push above is still the real deploy, so an unreachable server
        # is an inconvenience, not a failed publish.  Once the apex moves
        # to the tunnel this rsync BECOMES the deploy and the `|| echo'
        # has to go -- a silent failure would then leave the live site
        # stale with no sign of it.
        if rsync -az --delete --exclude '.git' \
             "$site_dest/" edge:/srv/www/personal/; then
          echo "publish: site staged to edge:/srv/www/personal"
        else
          echo "publish: note — server unreachable, staging copy skipped"
          server_steps_skipped="edge staging copy"
        fi
        _publish_server_warning "$server_steps_skipped"
      )
      return $?
      ;;
    ring)
      # philwebring.org: re-export every page, assemble the build tree,
      # then rsync it to the homelab over Netbird.  Unlike `site', the
      # push is NOT the deploy -- nothing serves this from GitHub.  Caddy
      # serves /srv/www/philwebring on the edge container (its own LXC
      # since 2026-08-22), so the rsync IS the deploy, and the build
      # tree stays gitignored.
      #
      # No provenance tag and no source commit here (both of which `site'
      # does): the ring repo is scheduled for a delete-and-recreate with
      # fresh history before it goes public (bead philwebring-ag2), so
      # tags on this history would not survive.  Commit sources the
      # ordinary way instead.
      #
      # `ring' is a reserved name, like site/cv/dissertation.
      local ring_src="$HOME/projects/philwebring"
      local ring_pages="$ring_src/site"
      local ring_out="$ring_src/public"
      local ring_host="edge"
      local ring_dest="/srv/www/philwebring/"
      if [[ ! -d "$ring_pages" ]]; then
        echo "publish: no philwebring sources at $ring_pages"
        return 1
      fi
      (
        set -e
        # Take whatever the other box pushed: the ring is edited from
        # this laptop and from the ai LXC, and the commit below would
        # diverge from a tree that has moved on without it.
        _pub_pull "$ring_src"
        mkdir -p "$ring_out"
        # Pages only -- shared/ is config.
        find "$ring_pages" -name '*.org' -not -path '*/shared/*' | sort |
          while IFS= read -r org; do
            _org_export_site "$org" || exit 1
          done
        # The faces the stylesheet names, self-hosted beside it. The
        # ring wears the personal site's typography, so it carries the
        # same woff2 files, copied the way `publish site' copies them.
        mkdir -p "$ring_out/fonts"
        cp "$ring_pages/shared/fonts/"*.woff2 "$ring_out/fonts/"
        # The stylesheet arrives from the exporter already content-hashed.
        # ring.js gets the same treatment here, because the hop pages
        # that reference it are hand-written rather than templated: the
        # sources keep the plain name and the BUILT copies carry the
        # hashed one.  Fingerprinting matters most for this file -- it
        # resolves hops from members.json at runtime, so a visitor
        # holding a stale copy walks a stale ring.
        ring_js="ring.$(sha256sum "$ring_src/ring.js" | cut -c1-8).js"
        rm -f "$ring_out"/ring.js "$ring_out"/ring.*.js
        cp "$ring_src/ring.js" "$ring_out/$ring_js"
        # The ring MECHANICS stay hand-written at the repo root, the same
        # way shared/template.html does: they are behaviour, not prose.
        # members.json is the roster and the ring's source of truth; it
        # is fetched at runtime rather than referenced from HTML, so
        # nothing could rewrite a hashed name -- it stays no-cache at
        # the server instead.
        cp "$ring_src/members.json" "$ring_out/"
        # embed.css is the member badge's stylesheet, linked BY NAME from
        # every member's site, so it is the one file here that must never
        # be fingerprinted.  Caddy serves it no-cache: edit it, publish,
        # and every badge in the ring changes on the next page load.
        cp "$ring_pages/shared/embed.css" "$ring_out/"
        for hop in next prev random; do
          sed "s|src=\"ring\.js\"|src=\"$ring_js\"|" \
            "$ring_src/$hop.html" > "$ring_out/$hop.html"
        done
        # Record before deploying: the sources are the account of what
        # the ring serves, so one gesture commits them and pushes them,
        # the way `publish site' does for the website sources.  A failed
        # deploy after this leaves a commit and no deploy, which shows
        # and can be re-run -- the other order hides the mismatch.
        git -C "$ring_src" add -A
        git -C "$ring_src" diff --cached --quiet ||
          git -C "$ring_src" commit -m "publish ring"
        git -C "$ring_src" push
        # --delete so a removed page disappears from the server too.
        rsync -az --delete "$ring_out/" "$ring_host:$ring_dest"
        echo "publish: philwebring deployed to $ring_host:$ring_dest"
      )
      return $?
      ;;
    *)
      src_dir="$HOME/scholarship/research-wip/documents/papers/$name"
      tex_name="paper.tex"
      dest_pdf="$HOME/scholarship/research-public/documents/papers/$name.pdf"
      ;;
  esac
  if [[ ! -d "$src_dir" ]]; then
    echo "publish: no such doc at $src_dir"
    return 1
  fi
  (
    set -e
    local server_steps_skipped=""
    _pub_pull "$HOME/scholarship/research-public"
    cd "$src_dir"
    if [[ "$name" == dissertation ]]; then
      # Chapters \inputpaperbody the papers' body.tex, the frontmatter prose
      # and the dissertation structure are org-authored too -- refresh all of
      # them before building.  find, not a glob: this file is sourced by both
      # zsh and bash (no-match globs differ).
      find "$HOME/scholarship/research-wip/documents/papers" \
           -mindepth 2 -maxdepth 2 -name paper.org |
        while IFS= read -r org; do
          _org_export_body "$org" || exit 1
        done
      find "$src_dir/frontmatter" -maxdepth 1 -name '*.org' |
        while IFS= read -r org; do
          _org_export_body "$org" || exit 1
        done
      _org_export_body "$src_dir/dissertation.org"
    elif [[ "$name" == cv ]]; then
      _org_export_body "$src_dir/cv.org"
    else
      _org_export_body "$src_dir/paper.org"
    fi
    latexmk -pdf -interaction=nonstopmode -halt-on-error "$tex_name"
    mkdir -p "$(dirname "$dest_pdf")"
    cp "${tex_name%.tex}.pdf" "$dest_pdf"
    # Website auto-sync: the Research page lists every PDF in
    # documents/papers/, so a paper publish regenerates it -- the new
    # paper appears on the site in the same push.  No-op for cv and
    # dissertation (the page doesn't list them) and before the website
    # exists.
    if [[ "$dest_pdf" == */documents/papers/* &&
          -f "$HOME/scholarship/website/research.org" ]]; then
      _org_export_site "$HOME/scholarship/website/research.org"
    fi
    # Same for the CV: its page embeds the CV body itself (the cv-body
    # token), so a cv publish regenerates the page in the same push.
    if [[ "$name" == cv && -f "$HOME/scholarship/website/cv.org" ]]; then
      _org_export_site "$HOME/scholarship/website/cv.org"
    fi
    cd "$HOME/scholarship/research-public"
    git add "$dest_pdf"
    if [[ -f research/index.html ]]; then
      git add research/index.html
    fi
    if [[ -f cv/index.html ]]; then
      git add cv/index.html
    fi
    git diff --cached --quiet || { git commit -m "." && git push; }
    # Provenance: tag the wip source this publish was built from, so every
    # public PDF traces back to its source. research-wip's git lives on
    # the homelab server now (the sync cron owns it), so the tag lands
    # there — it marks the newest sync commit, which can trail the
    # just-built tree by up to one cron interval. Non-fatal: an
    # unreachable server skips the tag, never the publish.
    tag="${name}-$(date +%F)"
    if ! ssh -o ConnectTimeout=5 services \
         "git --git-dir=/srv/git/research-wip.git tag -f '$tag' &&
          git --git-dir=/srv/git/research-wip.git push -q --force origin 'refs/tags/$tag'"; then
      echo "publish: note — server unreachable, provenance tag $tag skipped"
      server_steps_skipped="provenance tag $tag"
    fi
    _publish_server_warning "$server_steps_skipped"
  )
}

# ── The handbook ──────────────────────────────────────────────────────────────
# Every custom command and cross-tool workflow is written up in
# dotfiles-private/docs/workflows.org, one heading each.  `howto' is the
# lookup: no argument lists the headings, a name prints that section.
# A name matches a heading's title exactly, or its first word, a leading
# "The" ignored (so `howto packet' finds "packet" and not "The job packet,
# start to finish", and `howto job packet' finds the section); anything
# looser lists the candidates instead of guessing.
# The book is org, so Emacs opens it as a file too.
howto() {
  local book="$HOME/code/dotfiles-private/docs/workflows.org"
  if [[ ! -f "$book" ]]; then
    echo "howto: no handbook at $book (dotfiles-private not installed here?)"
    return 1
  fi
  if [[ -z "$1" ]]; then
    awk '/^\*+ / { n = length($1); sub(/^\*+ /, ""); printf "%*s%s\n", 2 * (n - 1), "", $0 }' "$book"
    return 0
  fi
  local q="$*" out
  out=$(awk -v q="$q" '
    BEGIN { q = tolower(q) }
    /^\*+ / {
      lvl = length($1)
      if (on && lvl <= plvl) exit
      if (!on) {
        t = $0; sub(/^\*+ /, "", t); t = tolower(t); sub(/^the /, "", t)
        if (t == q || index(t, q " ") == 1 || index(t, q "/") == 1 || index(t, q ",") == 1) { on = 1; plvl = lvl }
      }
    }
    on { print }
  ' "$book")
  if [[ -n "$out" ]]; then
    printf '%s\n' "$out"
    return 0
  fi
  out=$(awk -v q="$q" 'BEGIN { q = tolower(q) } /^\*+ / { t = $0; sub(/^\*+ /, "", t); if (index(tolower(t), q)) print "  " t }' "$book")
  if [[ -n "$out" ]]; then
    echo "howto: no heading named \"$q\"; these mention it:"
    printf '%s\n' "$out"
  else
    echo "howto: nothing in the handbook mentions \"$q\" (howto lists the headings)"
  fi
  return 1
}

# ── The job-application packet ────────────────────────────────────────────────
# documents/applications/jobs/ in research-wip holds one .org per component of a job
# application (research statement, teaching statement, teaching portfolio,
# diversity statement, research proposal, dissertation abstract, referees), a
# cover letter per school in letters/, and packet.org naming the order they are
# bound in.  Same arrangement as the dissertation, one level down: each
# component compiles alone AND flows into the combined document.
#
# Usage: packet                     every component, then the whole packet
#        packet research-statement  one component, alone
#        packet uchicago            letters/uchicago.org: that letter, and the
#                                   packet with it bound in first
#        packet --list              what can be built
#        packet sample <slug>       the writing sample: that paper, built as
#                                   the packet's file; --anonymous strips the
#                                   author for a search that reads blind
#        packet add <pdf> <name>    copy an outside PDF into exhibits/<name>.pdf
#        packet extract             convert the exhibits to markdown (marker,
#                                   in the daemon) so their text can be read
#
# PDFs land in ~/Documents/applications/jobs/ as Maung_Research-Statement.pdf and
# such: a search committee sees the file name, so the file name says who it is
# and what it is.  Interfolio takes one file per item, which is why every
# component is also built alone.
#
# Deliberately NOT part of `publish': that function copies into
# research-public, which GitHub Pages serves as raymondmaung.com.  No
# application material belongs there -- the evaluation exhibits carry student
# comments.  Nothing in this function writes outside ~/Documents and the
# scratch build directory.
#
# The CV and the writing sample are bound as exhibits from where their own
# pipelines leave them (`publish cv', a paper build); this function does not
# rebuild them, and says which exhibits were missing when it ends.

# Title-case a slug for an output file name: research-statement ->
# Research-Statement.  awk, not ${x^} or sed's \u: this file is sourced by
# both zsh and bash, and by a BSD sed on the Mac.
_packet_title() {
  printf '%s\n' "$1" | awk -F- '{
    for (i = 1; i <= NF; i++)
      printf "%s%s%s", (i > 1 ? "-" : ""), toupper(substr($i, 1, 1)), substr($i, 2)
    print ""
  }'
}

# latexmk DRIVER in DIR, into a scratch directory, and copy the PDF to DEST.
# Extra arguments go to latexmk (the -usepretex a per-school packet needs).
# Building out of tree keeps the aux files out of research-wip; a failed build
# keeps its directory, and the message names the log.
_packet_build() {
  local dir="$1" driver="$2" dest="$3"
  shift 3
  local build jobname rc label="${_build_label:-packet}"
  jobname="${driver%.tex}"
  build=$(mktemp -d -t packet.XXXXXX) || return 1
  (
    cd "$dir" || exit 1
    latexmk -pdf -interaction=nonstopmode -halt-on-error \
      -outdir="$build" -jobname="$jobname" "$@" "$driver"
  )
  rc=$?
  if [[ $rc -eq 0 && -f "$build/$jobname.pdf" ]]; then
    cp "$build/$jobname.pdf" "$dest" || return 1
    rm -rf "$build"
    echo "$label: wrote $dest"
    return 0
  fi
  echo "$label: $driver failed — log in $build/$jobname.log"
  return 1
}

# Every component .org, one per line.  README.org is the map of the
# directory: it builds nothing, and the export refuses it too
# (rm/org-paper-application-non-documents).
_packet_components() {
  local app="$1" org base
  find "$app" -maxdepth 1 -name '*.org' | sort | while IFS= read -r org; do
    base="${org##*/}"
    base="${base%.org}"
    case "$base" in README|packet) continue ;; esac
    printf '%s\n' "$base"
  done
}

# The components' bodies, refreshed.  packet.org \input's all of them, so they
# are exported before the packet is built -- a stale body would otherwise be
# bound in with nothing to show it.
_packet_export_components() {
  local app="$1" name
  _packet_components "$app" | while IFS= read -r name; do
    _org_export_body "$app/$name.org" || exit 1
  done
}

# Exhibits packet.org names that are not on disk.  The build leaves a
# placeholder page for each, so this is the only place it is said aloud.
# A line that is commented out -- in LaTeX with % or in Org with # -- is not
# a binding and is not asked about, so the match starts at the line.
_packet_missing_exhibits() {
  local app="$1" ex
  sed -n 's/^[[:space:]]*\\packetexhibit{[^}]*}{\([^}]*\)}.*/\1/p' "$app/packet.org" |
    while IFS= read -r ex; do
      [[ -f "$app/$ex" ]] || echo "packet: exhibit missing — $ex"
    done
}

packet() {
  local app="$HOME/scholarship/research-wip/documents/applications/jobs"
  local out="$HOME/Documents/applications/jobs"
  local target="$1"
  local name institution pretex letter_dir

  if [[ ! -d "$app" ]]; then
    echo "packet: no application directory at $app"
    return 1
  fi

  if [[ "$target" == "--list" || "$target" == "-l" ]]; then
    echo "components:"
    _packet_components "$app" | sed 's/^/  /'
    echo "letters:"
    find "$app/letters" -maxdepth 1 -name '*.org' 2>/dev/null | sort |
      while IFS= read -r f; do
        f="${f##*/}"
        printf '  %s\n' "${f%.org}"
      done
    return 0
  fi

  mkdir -p "$out" || return 1

  # The writing sample: a paper, built into the packet's directory.  The
  # paper's own build, not doublespace's -- a sample goes as the paper is
  # set.  Anonymized, the file name carries no name either: a blind search
  # sees the file name first.
  if [[ "$target" == sample ]]; then
    local slug="$2" anon="$3" paper_dir
    if [[ -z "$slug" ]]; then
      echo "usage: packet sample <paper-slug> [--anonymous]"
      return 1
    fi
    paper_dir="$HOME/scholarship/research-wip/documents/papers/$slug"
    if [[ ! -f "$paper_dir/paper.org" ]]; then
      echo "packet: no paper at $paper_dir"
      return 1
    fi
    _org_export_body "$paper_dir/paper.org" || return 1
    if [[ "$anon" == --anonymous ]]; then
      _packet_build "$paper_dir" paper.tex "$out/Writing-Sample.pdf" \
        '-usepretex=\def\paperanonymous{}'
    elif [[ -n "$anon" ]]; then
      echo "packet: unknown option $anon (only --anonymous)"
      return 1
    else
      _packet_build "$paper_dir" paper.tex "$out/Maung_Writing-Sample.pdf"
    fi
    return $?
  fi

  # An outside PDF, taken into exhibits/ under the packet's naming
  # (<kind>-<course-or-source>-<term>).  Never overwrites: an exhibit that
  # already has a markdown beside it would silently lose the match.
  if [[ "$target" == add ]]; then
    local src="$2" ex="$3"
    if [[ -z "$src" || -z "$ex" ]]; then
      echo "usage: packet add <pdf> <name>    e.g. packet add ~/Downloads/eval.pdf evals-biomedical-ethics-fa25"
      return 1
    fi
    if [[ ! -f "$src" ]]; then
      echo "packet: no such file: $src"
      return 1
    fi
    ex="${ex%.pdf}"
    if [[ -e "$app/exhibits/$ex.pdf" ]]; then
      echo "packet: exhibits/$ex.pdf exists; pick another name"
      return 1
    fi
    cp "$src" "$app/exhibits/$ex.pdf" || return 1
    echo "packet: added exhibits/$ex.pdf"
    echo "packet: to bind it whole, add to packet.org:  \\packetexhibit{Title}{exhibits/$ex.pdf}"
    echo "packet: for its text, run:  packet extract"
    return 0
  fi

  # The exhibits' text.  Conversion is rm-ai's (marker, with the claim and
  # cache machinery the Zotero cuts use), so it runs in the daemon and lands
  # a .md beside each PDF a little later; the daemon reports when it has.
  if [[ "$target" == extract ]]; then
    local reply
    if ! reply=$(emacsclient --eval '(rm/application-extract-exhibits)' 2>&1); then
      echo "packet: the Emacs daemon did not answer -- is it running?"
      echo "$reply"
      return 1
    fi
    # The reply is a quoted string, or nil when a conversion was queued.
    case "$reply" in
      nil|[0-9]*) echo "packet: converting in the daemon; the .md files land beside the PDFs" ;;
      *) echo "packet: ${reply#\"}" | sed 's/"$//' ;;
    esac
    return 0
  fi

  # A component, alone.
  if [[ -n "$target" && "$target" != packet && -f "$app/$target.org" ]]; then
    case "$target" in
      README)
        echo "packet: $target is not a document"
        return 1
        ;;
    esac
    _org_export_body "$app/$target.org" || return 1
    _packet_build "$app" "$target.tex" "$out/Maung_$(_packet_title "$target").pdf"
    return $?
  fi

  # A school: its cover letter, then the packet with that letter bound in.
  # Both, because a search wants the letter as its own upload as well.
  if [[ -n "$target" && "$target" != packet && -f "$app/letters/$target.org" ]]; then
    letter_dir="$app/letters"
    _org_export_body "$letter_dir/$target.org" || return 1
    _packet_build "$letter_dir" "$target.tex" \
      "$out/Maung_Cover-Letter_$(_packet_title "$target").pdf" || return 1
    # #+INSTITUTION: is the display name the packet's cover page carries.
    institution=$(sed -n 's/^#+INSTITUTION:[[:space:]]*//p' "$letter_dir/$target.org" | head -1)
    pretex="\\def\\packetletter{$target}"
    [[ -n "$institution" ]] && pretex="$pretex\\def\\packetfor{$institution}"
    _packet_export_components "$app" || return 1
    _org_export_body "$app/packet.org" || return 1
    _packet_build "$app" packet.tex \
      "$out/Maung_Application-Packet_$(_packet_title "$target").pdf" \
      "-usepretex=$pretex" || return 1
    _packet_missing_exhibits "$app"
    return 0
  fi

  if [[ -n "$target" && "$target" != packet ]]; then
    echo "packet: no component or letter named $target (packet --list)"
    return 1
  fi

  # No argument: every component alone, then the packet with no letter.
  # `packet packet' is the packet by itself.
  if [[ -z "$target" ]]; then
    _packet_components "$app" | while IFS= read -r name; do
      _org_export_body "$app/$name.org" || exit 1
      _packet_build "$app" "$name.tex" "$out/Maung_$(_packet_title "$name").pdf" || exit 1
    done || return 1
  else
    _packet_export_components "$app" || return 1
  fi
  _org_export_body "$app/packet.org" || return 1
  _packet_build "$app" packet.tex "$out/Maung_Application-Packet.pdf" || return 1
  _packet_missing_exhibits "$app"
}

# Build a grant application, or one item of it.  documents/applications/
# grants/<slug>/ in research-wip holds one .org per item the funder takes
# (proposal.org, budget.org, ...), bundle.org when a portal wants one PDF,
# exhibits/ for PDFs from outside the pipeline, and the call as call.pdf.
# The packet's arrangement, one directory per application -- with the
# funder's format as data on each item: #+FONTSIZE:, #+MARGINS:,
# #+SPACING: reach the generated driver as \def's the grants preamble
# reads, and #+PAGE_LIMIT: is checked here after the build, with pdfinfo,
# because a page over the limit is the one thing a funder will not read.
# PDFs land in ~/Documents/applications/grants/<slug>/ as Maung_Proposal.pdf
# and such -- one file per upload, named for the reader.
#
# A new grant is a copy of the template: cp -r template acls-2027.  Not
# part of `publish', like the packet: nothing here is public.

# Every item .org of a grant directory, one per line.  README.org is the
# map and bundle.org the bound order: neither is an item.
_grant_items() {
  local dir="$1" org base
  find "$dir" -maxdepth 1 -name '*.org' | sort | while IFS= read -r org; do
    base="${org##*/}"
    base="${base%.org}"
    case "$base" in README|bundle) continue ;; esac
    printf '%s\n' "$base"
  done
}

# Exhibits bundle.org names that are not on disk.  The build adds no page
# for one (the funder's form is bound as it comes or not at all), so this
# is the only place it is said aloud.  Commented-out lines are not bindings.
_grant_missing_exhibits() {
  local dir="$1" ex
  sed -n 's/^[[:space:]]*\\grantexhibit{[^}]*}{\([^}]*\)}.*/\1/p' "$dir/bundle.org" |
    while IFS= read -r ex; do
      [[ -f "$dir/$ex" ]] || echo "grant: exhibit missing — $ex"
    done
}

# The item's #+PAGE_LIMIT:, against the PDF just built.  Said aloud, not
# fatal: the PDF is still the thing to look at.
_grant_check_pages() {
  local org="$1" pdf="$2" limit pages
  limit=$(sed -n 's/^#+PAGE_LIMIT:[[:space:]]*//p' "$org" | head -1)
  [[ -n "$limit" ]] || return 0
  pages=$(pdfinfo "$pdf" 2>/dev/null | awk '/^Pages:/{print $2}')
  [[ -n "$pages" ]] || return 0
  if (( pages > limit )); then
    echo "grant: ${pdf##*/} runs $pages pages; the call allows $limit"
  fi
}

grant() {
  local root="$HOME/scholarship/research-wip/documents/applications/grants"
  local slug="$1" target="$2"
  local _build_label=grant
  local dir out name

  if [[ ! -d "$root" ]]; then
    echo "grant: no grants directory at $root"
    return 1
  fi

  if [[ -z "$slug" || "$slug" == "--list" || "$slug" == "-l" ]]; then
    find "$root" -mindepth 1 -maxdepth 1 -type d | sort | while IFS= read -r dir; do
      name="${dir##*/}"
      [[ "$name" == template ]] && continue
      printf '%s:' "$name"
      _grant_items "$dir" | tr '\n' ' ' | sed 's/^/ /'
      [[ -f "$dir/bundle.org" ]] && printf '+ bundle'
      echo
    done
    echo "template: cp -r $root/template $root/<slug>"
    return 0
  fi

  dir="$root/$slug"
  if [[ ! -d "$dir" ]]; then
    echo "grant: no grant named $slug (grant --list)"
    return 1
  fi
  out="$HOME/Documents/applications/grants/$slug"

  # An outside PDF into the grant's exhibits/, never overwriting.
  if [[ "$target" == add ]]; then
    local src="$3" ex="$4"
    if [[ -z "$src" || -z "$ex" ]]; then
      echo "usage: grant $slug add <pdf> <name>    e.g. grant $slug add ~/Downloads/transcript.pdf transcript-uic-2026"
      return 1
    fi
    if [[ ! -f "$src" ]]; then
      echo "grant: no such file: $src"
      return 1
    fi
    ex="${ex%.pdf}"
    mkdir -p "$dir/exhibits"
    if [[ -e "$dir/exhibits/$ex.pdf" ]]; then
      echo "grant: exhibits/$ex.pdf exists; pick another name"
      return 1
    fi
    cp "$src" "$dir/exhibits/$ex.pdf" || return 1
    echo "grant: added $slug/exhibits/$ex.pdf"
    echo "grant: to bind it whole, add to bundle.org:  \\grantexhibit{Title}{exhibits/$ex.pdf}"
    return 0
  fi

  mkdir -p "$out" || return 1

  # One item, alone.
  if [[ -n "$target" ]]; then
    case "$target" in
      README)
        echo "grant: README is not an item"
        return 1
        ;;
    esac
    if [[ ! -f "$dir/$target.org" ]]; then
      echo "grant: no item named $target in $slug (grant --list)"
      return 1
    fi
    _org_export_body "$dir/$target.org" || return 1
    if [[ "$target" == bundle ]]; then
      _grant_items "$dir" | while IFS= read -r name; do
        _org_export_body "$dir/$name.org" || exit 1
      done || return 1
      _packet_build "$dir" bundle.tex "$out/Maung_Application_$(_packet_title "$slug").pdf" || return 1
      _grant_missing_exhibits "$dir"
    else
      _packet_build "$dir" "$target.tex" "$out/Maung_$(_packet_title "$target").pdf" || return 1
      _grant_check_pages "$dir/$target.org" "$out/Maung_$(_packet_title "$target").pdf"
    fi
    return 0
  fi

  # No item named: every item alone, then the bundle if the grant has one.
  _grant_items "$dir" | while IFS= read -r name; do
    _org_export_body "$dir/$name.org" || exit 1
    _packet_build "$dir" "$name.tex" "$out/Maung_$(_packet_title "$name").pdf" || exit 1
    _grant_check_pages "$dir/$name.org" "$out/Maung_$(_packet_title "$name").pdf"
  done || return 1
  if [[ -f "$dir/bundle.org" ]]; then
    _org_export_body "$dir/bundle.org" || return 1
    _packet_build "$dir" bundle.tex "$out/Maung_Application_$(_packet_title "$slug").pdf" || return 1
    _grant_missing_exhibits "$dir"
  fi
}

# A marked-up PDF of what changed between two versions of a paper --
# deletions struck through, additions underlined, the paper otherwise
# set as usual. For an advisor who wants to read what is new rather
# than re-read the whole draft. Either side may be a paper.org, a
# body.tex, a paper directory, or a research-wip slug, so the old side
# can be whatever copy the advisor still has:
#
#   paperdiff ~/Downloads/symmetry-july.org symmetry-reality
#
# Deliberately not git-backed: research-wip on this laptop is a pure
# Syncthing tree with no .git (its history lives on services, at
# /srv/git/research-wip.git), and the versions that matter here are the
# ones that were actually sent, which no history records anyway.
paperdiff() {
  "$HOME/code/dotfiles/shell/paperdiff.sh" "$@"
}

# Clear stale latexmk build artifacts in the cwd. Use when builds fail with
# stale-aux symptoms (runaway argument on a contentsline, biber's "malformed
# bcf", latexmk's "Nothing to do" with a cached error). Keeps the PDF so any
# open viewer doesn't lose its file; reruns latexmk to regenerate.
texclear() {
  if ! ls *.tex >/dev/null 2>&1; then
    echo "texclear: no .tex files in $PWD"
    return 1
  fi
  latexmk -c
  latexmk -pdf -interaction=nonstopmode
}

# List every key the Emacs config binds, in the terminal.
# Usage: keybinds          → all of them, by the place each works in
#        keybinds <word>   → the lines that contain <word> (key, command or text)
# The list comes from the config itself (tools/keybinds-inventory.el in the
# emacs repo, run in batch), so it cannot drift from the code. That run takes
# some seconds, so the output is kept in the cache and made again only when a
# .el file of the config is newer than it.
keybinds() {
  local repo="$HOME/code/emacs"
  local cache="${XDG_CACHE_HOME:-$HOME/.cache}/emacs-keybinds.txt"
  if [[ ! -f "$repo/tools/keybinds-inventory.el" ]]; then
    echo "keybinds: no emacs repo at $repo" >&2
    return 1
  fi
  if [[ ! -s "$cache" ]] || [[ -n "$(find "$repo/runtime" "$repo/tools/keybinds-inventory.el" \
        -name '*.el' -newer "$cache" -print -quit 2>/dev/null)" ]]; then
    echo "keybinds: the config changed, reading it again (some seconds)..." >&2
    local work
    work="$(mktemp -d)" || return 1
    if (cd "$repo" && RM_EMACS_VALIDATE=1 \
          RM_EMACS_STATE_DIR="$work/state" RM_EMACS_CACHE_DIR="$work/cache" \
          emacs -Q --batch -l runtime/early-init.el -l runtime/init.el \
            -l tools/keybinds-inventory.el -f rm-keybinds-custom-print \
            >"$work/out" 2>"$work/err") && [[ -s "$work/out" ]]; then
      mkdir -p "$(dirname "$cache")" && mv "$work/out" "$cache"
      rm -rf "$work"
    else
      echo "keybinds: Emacs could not load the config:" >&2
      tail -n 5 "$work/err" >&2
      rm -rf "$work"
      return 1
    fi
  fi
  # A terminal gets lines cut to its width; a pipe gets them whole.
  local width=0
  [[ -t 1 ]] && width="${COLUMNS:-0}"
  awk -v q="$*" -v w="$width" '
    BEGIN { q = tolower(q) }
    function show(s) { print (w > 0 ? substr(s, 1, w) : s) }
    /^[^ ]/ { head = $0; next }
    /^  / && (q == "" || index(tolower($0), q)) {
      if (head != "") { if (shown) print ""; show(head); head = ""; shown = 1 }
      show($0)
    }' "$cache"
}

# Build a double-spaced, narrower-margin copy of a paper for handoff. Runs
# from the paper folder; output goes to ~/Documents so the paper folder stays
# clean. No wrapper file persists — overrides are passed inline via \def.
# Usage: doublespace [file] [output-name]
#   doublespace                      → the org source in $PWD → <name>-doublespaced.pdf
#   doublespace paper.org            → ~/Documents/<paper>/paper-doublespaced.pdf
#   doublespace paper.org foo        → ~/Documents/<paper>/foo.pdf
#   doublespace paper.org foo.pdf    → ~/Documents/<paper>/foo.pdf  (trailing .pdf optional)
# Org is the authoring surface, so the argument is optional and names the org
# source. A bare name or a .tex still resolves to the same document.
# Each build also keeps its source under <out-dir>/sources/, which is what
# `paperdiff' reads to show what changed since a draft was sent.
doublespace() {
  local input="$1"
  local out_name="$2"
  local org tex
  if [[ -z "$input" ]]; then
    # No argument: build whichever document this directory holds.
    local candidate
    for candidate in paper.org dissertation.org cv.org; do
      [[ -f "$candidate" ]] && { org="$candidate"; break; }
    done
    if [[ -z "$org" ]]; then
      echo "doublespace: no org source in $PWD (expected paper.org, dissertation.org or cv.org)"
      return 1
    fi
  else
    local base="${input%.tex}"
    base="${base%.org}"
    # maung_cv.tex is the driver cv.org generates; accept either name.
    [[ "$base" == maung_cv ]] && base="cv"
    org="${base}.org"
  fi
  case "$org" in
    cv.org) tex="maung_cv.tex" ;;
    *)      tex="${org%.org}.tex" ;;
  esac
  # The .tex are generated artifacts — refresh from the org source first so a
  # clean tree (or stale artifact) still builds the current content. A .tex
  # with no org beside it is built as-is, for one-off files outside the
  # org-authored set.
  if [[ -f "$org" ]]; then
    _org_export_body "$PWD/$org" || return 1
    if [[ ! -f "$tex" ]]; then
      echo "doublespace: export of $org produced no $tex"
      return 1
    fi
  elif [[ ! -f "$tex" ]]; then
    echo "doublespace: file not found: $org (and no $tex to fall back on)"
    return 1
  fi
  local jobname="${tex%.tex}-doublespaced"
  if [[ -n "$out_name" ]]; then
    out_name="${out_name%.pdf}"
    # Sanitize path separators: filenames with `/` would try to write into a
    # nonexistent subdirectory. Replace with `-` so e.g. "draft-6/28" becomes
    # "draft-6-28". Also strip leading dots so we don't create hidden files.
    out_name="${out_name//\//-}"
    out_name="${out_name#.}"
  else
    out_name="$jobname"
  fi
  local paper_slug
  paper_slug=$(basename "$PWD")
  local out_dir="$HOME/Documents/$paper_slug"
  local build_dir
  build_dir=$(mktemp -d -t doublespace.XXXXXX)
  mkdir -p "$out_dir"
  latexmk -pdf -interaction=nonstopmode \
    -outdir="$build_dir" -jobname="$jobname" \
    -usepretex='\def\paperspacing{\doublespacing}\def\paperleftmargin{1.25in}\def\paperrightmargin{1.25in}' \
    "$tex"
  local rc=$?
  if [[ $rc -eq 0 && -f "$build_dir/${jobname}.pdf" ]]; then
    local dest="$out_dir/${out_name}.pdf"
    if cp "$build_dir/${jobname}.pdf" "$dest"; then
      echo "doublespace: wrote $dest"
      # Keep the source this PDF was built from, beside it. A sent draft
      # is the only baseline `paperdiff' can work from -- research-wip
      # has no local git, and the PDF itself cannot be diffed with any
      # fidelity. Two copies: one carrying the PDF's own name, so
      # paperdiff can find it from the PDF, and one dated, so today's
      # send survives the next build overwriting the first.
      local src_dir="$out_dir/sources" stamp
      if [[ -f "$org" ]]; then stamp="$PWD/$org"
      elif [[ -f "$tex" ]]; then stamp="$PWD/$tex"; fi
      if [[ -n "$stamp" ]] && mkdir -p "$src_dir"; then
        local ext="${stamp##*.}"
        cp "$stamp" "$src_dir/${out_name}.${ext}"
        cp "$stamp" "$src_dir/${out_name}-$(date +%F).${ext}"
      fi
    else
      echo "doublespace: build succeeded but copy to $dest failed"
      rc=1
    fi
  else
    echo "doublespace: build failed (rc=$rc)"
  fi
  rm -rf "$build_dir"
  return $rc
}

# Split a PDF into 20-page chunks. Prompts for output directory each time.
# Original file is never modified. Usage: pdfsplit foo.pdf
pdfsplit() {
  if [[ -z "$1" ]]; then
    echo "usage: pdfsplit <file.pdf>"
    return 1
  fi
  local input="$1"
  local outdir
  read "outdir?Output directory: "
  if [[ -z "$outdir" ]]; then
    echo "pdfsplit: no output directory given, aborting"
    return 1
  fi
  outdir="${outdir/#\~/$HOME}"
  mkdir -p "$outdir" || return 1
  qpdf --split-pages=20 "$input" "$outdir/$(basename "$input")"
}

# fzf shell integration — Ctrl-T (file picker), Ctrl-R (history), Alt-C
# (cd into subdir), plus fuzzy tab-completion. Arch ships the integration
# scripts in /usr/share/fzf/; guarded so machines without fzf installed
# fall through silently.
if [ -n "${ZSH_VERSION:-}" ]; then
    [ -f /usr/share/fzf/key-bindings.zsh ] && source /usr/share/fzf/key-bindings.zsh
    [ -f /usr/share/fzf/completion.zsh ]   && source /usr/share/fzf/completion.zsh
elif [ -n "${BASH_VERSION:-}" ]; then
    [ -f /usr/share/fzf/key-bindings.bash ] && source /usr/share/fzf/key-bindings.bash
    [ -f /usr/share/fzf/completion.bash ]   && source /usr/share/fzf/completion.bash
fi

# zoxide - smarter cd. Pick the init flavor matching the running shell so
# this file works under bash too (the filename says zshrc for historical
# reasons; ~/.bashrc also sources it). `zoxide init zsh` emits zsh-only
# array-slicing syntax (${(@)precmd_functions:#__zoxide_hook}) that bash
# chokes on with "bad substitution" at every prompt.
if [ -n "${ZSH_VERSION:-}" ]; then
    eval "$(zoxide init zsh)"
elif [ -n "${BASH_VERSION:-}" ]; then
    eval "$(zoxide init bash)"
fi

# One command to run when the Omarchy bar shows the update pill: `update`.
#
# `omarchy update` is thorough on its own -- it prunes the package cache, takes
# a Snapper snapshot, refreshes the keyrings, upgrades pacman + AUR + mise
# tools, runs the migrations, and offers the reboot. This wrapper adds only
# what omarchy does not do, and repeats nothing it does:
#
#   tmux    the update runs in a terminal window, and a window that dies
#           mid-transaction takes a 300-package upgrade with it. The tmux
#           session outlives the window, the compositor, and this shell.
#   power   a kernel or bootloader upgrade on battery is the one cheap way to
#           end up with half an initramfs.
#   pacnew  pacman writes a .pacnew beside every config a package changed and
#           you had edited, and never applies it. They accumulate silently
#           until a stale config breaks a boot, so they are merged BEFORE the
#           new packages land -- not after, when the boot already depends on
#           what you skipped.
#   emacs   the daemon cannot survive its own upgrade. It is stopped here and
#           restarted afterwards, and the config gate runs when the version
#           moved.
#   repos   migrations write through the ~/.config symlinks into the dotfiles
#           working trees. A clean tree beforehand is what makes that
#           write-through readable as a git diff.
#   bloat   migrations also install programs (4.6.0: local AI apps, two more
#           coding agents, podman). The postflight names every package the
#           update added and removes the ones listed in
#           omarchy/unwanted.packages, so "no" is said once per package and
#           kept in git. It also names launcher entries and menu rows whose
#           command went away with a removal.
#   hermes  Hermes Desktop is a git checkout, outside pacman. gabriel-sync
#           (dotfiles-private) moves it when Gabriel Core has moved.
#
# Usage: update           → preflight, update inside tmux, then postflight
#        update -y        → the same, unattended (passes -y to omarchy update)
#        update --check   → preflight report only; changes nothing
#        update --post    → postflight only (re-run after a reboot)
#        update --post -y → the same; removes unwanted packages unasked
update() {
  local state="$HOME/.local/state/sysupdate"
  local repos=(~/code/dotfiles ~/code/dotfiles-private ~/code/emacs
               ~/scholarship/research-wip ~/scholarship/website ~/code/homelab)
  # Packages worth naming before you say yes. The first group can leave the
  # machine unbootable if the transaction is cut short; the rest only cost a
  # session.
  local boot_pkgs='linux|linux-lts|linux-firmware|systemd|glibc|mkinitcpio|limine[a-z-]*|sddm|nvidia[a-z-]*'
  local watch_pkgs="$boot_pkgs|hyprland|aquamarine|mesa|pacman|archlinux-keyring|poppler|emacs-wayland|qt6-base"
  local boot_re="^($boot_pkgs) " watch_re="^($watch_pkgs) "
  # Set by the preflight, read by the run: a boot-critical batch on battery
  # flips the confirmation from "press enter" to "type y".
  local risky=""
  local unwanted="$HOME/code/dotfiles/omarchy/unwanted.packages"
  mkdir -p "$state"

  # Portable prompt: this file is sourced by both zsh and bash, and zsh's
  # `read "?prompt"` is a syntax error in one of them. A second argument of
  # "n" makes the answer required rather than assumed.
  _update_ask() {
    local reply
    if [[ ${2:-y} == n ]]; then
      printf '%s [y/N] ' "$1"
      read -r reply
      [[ $reply == [Yy]* ]]
    else
      printf '%s [Y/n] ' "$1"
      read -r reply
      [[ -z $reply || $reply == [Yy]* ]]
    fi
  }

  _update_pacnew() {
    find /etc -type f \( -name '*.pacnew' -o -name '*.pacsave' \) 2>/dev/null
  }

  # The names in the denylist, comments and blank lines dropped.
  _update_unwanted_names() {
    sed 's/#.*//' "$unwanted" 2>/dev/null | tr -d ' \t' | grep . | sort -u
  }

  # The denylisted packages that are installed now.
  _update_unwanted() {
    _update_unwanted_names | comm -12 - <(pacman -Qq | sort)
  }

  # True when a command line can no longer run: its command is gone, it is a
  # wrapper script whose exec target is gone, or it starts a coding agent
  # whose package is gone (the omarchy-agent wrapper itself always exists).
  _update_dead() {
    local line="$1" cmd cmd_path target agent
    cmd=$(printf '%s\n' "$line" | awk '{
      for (i = 1; i <= NF; i++) {
        if ($i == "env" || $i ~ /^[A-Za-z_][A-Za-z0-9_]*=/) continue
        gsub(/"/, "", $i); print $i; exit
      }}')
    [[ -z $cmd ]] && return 1
    cmd_path=$(command -v -- "$cmd" 2>/dev/null) || return 0
    case $line in
      *"omarchy-agent --agent "*)
        agent=${line#*--agent }; agent=${agent%% *}
        [[ -x /usr/bin/$agent ]] || return 0 ;;
    esac
    [[ -f $cmd_path && $(head -c 2 "$cmd_path" 2>/dev/null) == '#!' ]] || return 1
    target=$(sed -n 's/^exec \(\/[^ "]*\).*/\1/p' "$cmd_path" | head -1)
    [[ -n $target && ! -e $target ]]
  }

  _update_preflight() {
    local f n
    echo "── preflight ─────────────────────────────────────────"

    # checkupdates syncs a throwaway database, so it is slow. Everything below
    # reads this one capture instead of asking again.
    checkupdates 2>/dev/null >"$state/pending"
    printf 'pending: %s repo, %s AUR\n' \
      "$(wc -l <"$state/pending")" \
      "$( (paru -Qua 2>/dev/null || yay -Qua 2>/dev/null) | wc -l )"

    # Boot-critical names first, because a truncated list must not be the
    # reason you did not see the kernel move.
    local nwatch
    nwatch=$(grep -cE "$watch_re" "$state/pending" 2>/dev/null)
    { grep -E "$boot_re" "$state/pending"
      grep -E "$watch_re" "$state/pending" | grep -vE "$boot_re"; } 2>/dev/null |
      awk '{printf "  %s %s→%s\n", $1, $2, $4}' | head -8
    ((nwatch > 8)) && printf '  +%s more watched\n' "$((nwatch - 8))"

    # A kernel or bootloader upgrade that loses power halfway is the failure
    # this whole function exists to prevent.
    if grep -qE "$boot_re" "$state/pending" 2>/dev/null &&
       [[ $(cat /sys/class/power_supply/AC/online 2>/dev/null || echo 1) == 0 ]]; then
      echo "power:   ON BATTERY, and the kernel or bootloader is in this batch"
      risky=1
    fi

    # Emacs holds unsaved work. Save unconditionally; the daemon itself is only
    # stopped when its own package is upgrading, and the postflight restarts it.
    if systemctl --user is-active --quiet emacs 2>/dev/null; then
      emacsclient -e '(save-some-buffers t)' >/dev/null 2>&1 &&
        echo "emacs:   buffers saved"
      grep -q '^emacs' "$state/pending" &&
        echo "emacs:   UPGRADING -- the daemon stops for the run and restarts after"
    fi

    for f in "${repos[@]}"; do
      [[ -d $f/.git ]] || continue
      n=$(git -C "$f" status --porcelain | wc -l)
      ((n)) && printf 'dirty:   %s (%s file(s))\n' "$(basename "$f")" "$n"
    done

    n=$(_update_pacnew | wc -l)
    ((n)) && echo "pacnew:  $n unmerged -- merge these BEFORE the update"

    n=$(_update_unwanted | wc -l)
    ((n)) && echo "unwanted: $n installed -- the postflight removes them"

    pacman -Qqe | sort >"$state/explicit.before"
    pacman -Q emacs-wayland 2>/dev/null >"$state/emacs.before"
    ls "$HOME/.local/state/omarchy/toggles/hypr" 2>/dev/null >"$state/toggles.before"
  }

  _update_postflight() {
    local f n noconfirm=""
    [[ ${1:-} == -y ]] && noconfirm=--noconfirm
    echo
    echo "── postflight ────────────────────────────────────────"

    if [[ -f $state/emacs.stopped ]]; then
      rm -f "$state/emacs.stopped"
      systemctl --user start emacs && echo "emacs: daemon restarted"
    fi

    # What the update installed that was not here before. A name on the
    # denylist is not news; it is removed just below.
    if [[ -f $state/explicit.before ]]; then
      f=$(pacman -Qqe | sort | comm -13 "$state/explicit.before" - |
        grep -vxFf <(_update_unwanted_names) | tr '\n' ' ')
      if [[ -n ${f// /} ]]; then
        echo "new packages: $f"
        echo "  to refuse one for good, add it to omarchy/unwanted.packages"
      fi
    fi

    # The removal runs before the pdf-tools check on purpose: -s also takes
    # dependencies nothing else needs, and that check is what would notice.
    # (install.sh marks poppler-glib and qpdf explicit for the same reason.)
    f=$(_update_unwanted)
    if [[ -n $f ]]; then
      echo "unwanted: $(printf '%s\n' "$f" | tr '\n' ' ')"
      if [[ -t 0 ]]; then
        printf '%s\n' "$f" | xargs -o sudo pacman -Rns $noconfirm ||
          echo "  not removed -- see the pacman message above"
      else
        echo "  no terminal here -- run update --post in one to remove them"
      fi
    fi

    # A removal can leave a launcher entry or a menu row that starts nothing.
    # A row hidden with parent "unlisted" is already dealt with.
    while IFS= read -r f; do
      while IFS= read -r n; do
        _update_dead "$n" && { echo "dead launcher entry: ${f##*/}"; break; }
      done < <(sed -n 's/^Exec=//p' "$f")
    done < <(find "$HOME/.local/share/applications" -maxdepth 1 -name '*.desktop' 2>/dev/null)
    while IFS= read -r f; do
      n=${f#*\"action\": \"}; n=${n%%\"*}
      _update_dead "$n" && echo "dead menu row: $(printf '%s' "$f" | sed 's/^ *"\([^"]*\)".*/\1/') ($n)"
    done < <(grep '"action": "' "$HOME/code/dotfiles/omarchy/extensions/omarchy-menu.jsonc" 2>/dev/null |
      grep -v '"parent": "unlisted"')

    # pdf-tools ships a compiled epdfinfo linked against a versioned poppler.
    # A poppler soname bump breaks PDF viewing in Emacs until it is rebuilt.
    f=$(find ~/.local/share/emacs/elpa -name epdfinfo -type f 2>/dev/null | head -1)
    if [[ -n $f ]] && ldd "$f" 2>/dev/null | grep -q 'not found'; then
      echo "pdf-tools: epdfinfo has broken links -- run M-x pdf-tools-install"
    fi

    # A major Emacs upgrade invalidates the eln cache and can break packages.
    # Run the config's own gate (batch load, byte-compile, tests) before
    # trusting a daemon to it. check.sh, not `-l init.el': without
    # early-init.el the package directory is the stock default, and
    # use-package would install every package into ~/code/emacs/elpa.
    if [[ -f $state/emacs.before ]] &&
       ! diff -q "$state/emacs.before" <(pacman -Q emacs-wayland 2>/dev/null) >/dev/null; then
      echo "emacs: version changed -- running the config gate (check.sh)"
      (cd ~/.config/emacs && ./check.sh) 2>&1 | tail -5
    fi

    # The raymond.* shell plugins are forks of stock ones. When an update
    # removes a type a fork uses, the shell loads the stock plugin instead and
    # says so only in the journal (4.6.0: the stock bar and its white mist).
    # Read what the running shell logged since it last started.
    f=$(journalctl --user -b -t omarchy-shell -o cat --no-pager 2>/dev/null |
      awk '/Configuration Loaded/ { buf = "" } { buf = buf "\n" $0 } END { print buf }' |
      grep -E 'failed to load|plugins/raymond\.[^ ]*: .*(is not a type|is not installed|Cannot assign)' |
      sort -u | head -5)
    if [[ -n $f ]]; then
      echo "shell: a forked plugin did not load -- the stock one is on screen"
      printf '%s\n' "$f" | sed 's/^ */  /' | cut -c1-200
    fi

    # A Hyprland toggle the update added loads after the hypr config and can
    # override it (4.6.0: dock-glassy.lua changed the blur).
    if [[ -f $state/toggles.before ]]; then
      f=$(ls "$HOME/.local/state/omarchy/toggles/hypr" 2>/dev/null |
        grep -vxFf "$state/toggles.before")
      [[ -n $f ]] && printf 'hypr toggle added by the update: %s\n' $f
    fi

    for f in "${repos[@]}"; do
      [[ -d $f/.git ]] || continue
      n=$(git -C "$f" status --porcelain | wc -l)
      ((n)) && printf 'migration touched: %s (%s file(s)) -- review the diff\n' \
        "$(basename "$f")" "$n"
    done

    n=$(_update_pacnew | wc -l)
    if ((n)); then
      echo "pacnew: $n unmerged"
      _update_pacnew | sed 's/^/  /'
      echo "  merge: sudo DIFFPROG='nvim -d' pacdiff"
    fi

    # omarchy update offers its own reboot, so this only speaks up when that
    # offer was declined and the state file is still there.
    [[ -f $HOME/.local/state/omarchy/reboot-required ]] && echo "REBOOT required"
    if [[ -f $state/pending ]] && grep -qE '^linux ' "$state/pending"; then
      echo "rolled back?  pick the pre-update snapshot in the Limine boot menu"
    fi
    echo "log: /tmp/omarchy-update.log"

    # Last, because it can take minutes when it has work to do.
    command -v gabriel-sync >/dev/null 2>&1 && gabriel-sync
  }

  _update_run() {
    local unattended="$1"

    # A pacnew that predates this update is a config the NEXT boot may depend
    # on. Merging first is the whole point of doing it here rather than in the
    # postflight.
    if _update_pacnew | grep -q . && [[ -z $unattended ]]; then
      if _update_ask "merge the pending .pacnew files first?"; then
        sudo DIFFPROG='nvim -d' pacdiff
      fi
    fi

    if [[ -z $unattended ]]; then
      if [[ -n $risky ]]; then
        _update_ask "proceed anyway, on battery?" n || { echo "aborted"; return 1; }
      else
        _update_ask "proceed with the update?" || { echo "aborted"; return 1; }
      fi
    fi

    # The daemon cannot be upgraded underneath itself: the running process
    # keeps mapping files the new package replaced. Stopping it here and
    # leaving a marker is what lets the postflight bring it back.
    if grep -q '^emacs' "$state/pending" 2>/dev/null &&
       systemctl --user is-active --quiet emacs 2>/dev/null; then
      systemctl --user stop emacs && touch "$state/emacs.stopped" &&
        echo "emacs: daemon stopped for the upgrade"
    fi

    # -A attaches to an update already in flight instead of starting a second
    # one, which the omarchy lock would refuse anyway.
    if [[ -n $TMUX ]]; then
      tmux new-session -A -d -s sysupdate "omarchy update $unattended"
      tmux switch-client -t sysupdate
    else
      tmux new-session -A -s sysupdate "omarchy update $unattended"
    fi
  }

  case "${1:-}" in
    --check) _update_preflight ;;
    --post)  _update_postflight "${2:-}" ;;
    -y|"")
      _update_preflight
      _update_run "${1:-}" || return 1
      _update_postflight "${1:-}"
      ;;
    *) echo "update: unknown option $1" >&2; return 1 ;;
  esac
}

# The old name, kept because muscle memory outlives a rename.
sysupdate() { update "$@"; }
