#!/usr/bin/env bash
# @file lang/git/index.sh
# @brief Loader and manifest of the Git toolkit: one stub per public function, real code loaded on first use.
# @description
#   Layout: `lang/git/<group>/<action>.sh` holds exactly one public function `shell::git::<group>::<action>`;
#   `lang/git/_core/*.sh` holds the private helpers `_shell::git::core::*`.
#
#   Every line below is the manifest: the stub of a public function and the file it loads. Nothing is globbed,
#   so a stray file is never executed and the load order is fixed. On the first call of a stub, the `_core`
#   files are sourced once, then the action file, then the call is repeated with the same arguments and
#   standard streams, and its exit status is returned. `declare -F`/`type` report the stub as a function from
#   the first moment.
#
#   Contributor rule: no command substitutions, external commands, file reads or network at the top level of
#   any file here. A file defines functions and nothing else (defaults of SHELL_GIT_* go in `_shell::git::core::env`).
#
#   Groups: branch commit stage log remote stash repo flow (the toolkit) and tag config diff patch isolate open
#   notify manage (the functions that existed before it). A function keeps its public name wherever its file
#   is: `repos::*` lives in repo/, `branch::stash::*` in stash/, `history::fzf` in log/, `telegram::*` in notify/.
#   File names are the rest of the function name with `::` written `_` (`commit::pick::fzf::local` is
#   commit/pick_fzf_local.sh).
#
#   Private helpers (`_shell::git::*`) sit in the file of the one public function that uses them, or, when
#   several files use them, in `<group>/_<family>.sh` (never a public function there). A helper that another
#   file or a test calls has a stub in the `internal` section, so it is reachable without loading its file first;
#   every private helper of an action file has one.
#
#   Not part of this toolkit yet (backlog): branch::{worktree,prune}, commit::{edit,undo,split,reword,
#   cherry-pick}, stage::{diff,reset,partial,restore}, log::{range,contributors,recent,bisect},
#   remote::{ahead,behind,tracking,url,pick}, stash::{pop,diff,branch}, repo::{large,orphans,integrity,
#   conflicts,contributors,activity}, flow::{finish,update,prune,publish}.

# @internal
# @description Source the private helpers (`_core/*.sh`) once, in a fixed order.
# @exitcode 0 Loaded.
# @exitcode 1 A helper file failed to load.
# @example
#   _shell::git::core::boot
#
_shell::git::core::boot() {
	local root="${_SHELL_LAZY_ROOT:-$SHELL_SRC_DIR}/lang/git" name
	[ "${_SHELL_GIT_BOOTED-}" = "1" ] && return 0
	for name in env version state ui fzf confirm backup refs branch commit stage log remote stash repo flow; do
		# shellcheck source=/dev/null
		source "$root/_core/$name.sh" || {
			printf 'shell: failed to load %s\n' "$root/_core/$name.sh" >&2
			return 1
		}
	done
	_SHELL_GIT_BOOTED=1
	return 0
}

# @internal
# @description Stub body: load the toolkit helpers and the action file, then run the function again.
# @arg $1 string Action file without extension, relative to lang/git (for example `branch/pick`).
# @arg $2 string The public function name.
# @arg $@ string The caller's arguments, passed through unchanged.
# @exitcode * The function's own; 127 when the file does not define it; 1 when a file failed to load.
# @example
#   _shell::git::core::lazy branch/pick shell::git::branch::pick "$@"
#
_shell::git::core::lazy() {
	local rel="$1" fn="$2" root="${_SHELL_LAZY_ROOT:-$SHELL_SRC_DIR}/lang/git"
	shift 2
	_shell::git::core::boot || return 1
	case "${_SHELL_GIT_LOADED-}" in
	*"|$rel|"*)
		printf 'shell: %s is not defined by %s.sh\n' "$fn" "$rel" >&2
		return 127
		;;
	esac
	_SHELL_GIT_LOADED="${_SHELL_GIT_LOADED:-|}$rel|"
	# shellcheck source=/dev/null
	source "$root/$rel.sh" || {
		printf 'shell: failed to load %s\n' "$root/$rel.sh" >&2
		return 1
	}
	"$fn" "$@"
}

# --- manifest: branch
# @description Fuzzy-pick a local or remote branch and print its name.
#   Loaded on first call from lang/git/branch/pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::branch::pick -h
#
shell::git::branch::pick() { _shell::git::core::lazy branch/pick shell::git::branch::pick "$@"; }

# @description Pick among the branches you checked out recently.
#   Loaded on first call from lang/git/branch/recent.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::branch::recent -h
#
shell::git::branch::recent() { _shell::git::core::lazy branch/recent shell::git::branch::recent "$@"; }

# @description Delete merged local branches after a multi-select, a summary and a confirmation.
#   Loaded on first call from lang/git/branch/cleanup.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::branch::cleanup -h
#
shell::git::branch::cleanup() { _shell::git::core::lazy branch/cleanup shell::git::branch::cleanup "$@"; }

# @description Compare two branches: ahead/behind counts, commits on each side, changed files.
#   Loaded on first call from lang/git/branch/compare.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::branch::compare -h
#
shell::git::branch::compare() { _shell::git::core::lazy branch/compare shell::git::branch::compare "$@"; }

# @description Fetches a specific remote branch, checks it out, and syncs local state to the remote tip. Detects uncommitted changes and unpushed local commits, then shows an fzf strategy picker only when the local state requires a decision.
#   Loaded on first call from lang/git/branch/checkout.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::checkout -h
#
shell::git::branch::checkout() { _shell::git::core::lazy branch/checkout shell::git::branch::checkout "$@"; }

# @description Checks out the currently active branch by name, effectively re-checking it out. This is useful for triggering branch-specific hooks or refreshing the working tree without switching to a different branch. If not inside a Git repository, an error
#   Loaded on first call from lang/git/branch/checkout_current.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::checkout::current -h
#
shell::git::branch::checkout::current() { _shell::git::core::lazy branch/checkout_current shell::git::branch::checkout::current "$@"; }

# @description Creates one or more local Git branches, pushes each to origin with upstream tracking, then restores the original branch.
#   Loaded on first call from lang/git/branch/create.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::create -h
#
shell::git::branch::create() { _shell::git::core::lazy branch/create shell::git::branch::create "$@"; }

# @description Syncs all remote branches to local: fetches and prunes all remotes, creates local tracking branches for new remote branches, and fast-forwards local branches that have no local-only commits ahead of origin.
#   Loaded on first call from lang/git/branch/sync.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::sync -h
#
shell::git::branch::sync() { _shell::git::core::lazy branch/sync shell::git::branch::sync "$@"; }

# @description Deletes one or more Git branches both locally (force-delete) and on the remote origin, then restores the originally checked-out branch.
#   Loaded on first call from lang/git/branch/remove.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::remove -h
#
shell::git::branch::remove() { _shell::git::core::lazy branch/remove shell::git::branch::remove "$@"; }

# @description Presents an interactive fzf picker of git push strategies for a given branch, confirms with the user, then executes the selected command.
#   Loaded on first call from lang/git/branch/push.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::push -h
#
shell::git::branch::push() { _shell::git::core::lazy branch/push shell::git::branch::push "$@"; }

# @description Convenience wrapper around shell::git::branch::push that automatically detects the currently checked-out branch and invokes the push command for it.
#   Loaded on first call from lang/git/branch/push_current.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::push::current -h
#
shell::git::branch::push::current() { _shell::git::core::lazy branch/push_current shell::git::branch::push::current "$@"; }

# @description Convenience wrapper around shell::git::branch::push that automatically detects the currently checked-out branch and invokes a force-push command for it.
#   Loaded on first call from lang/git/branch/push_current_force.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::push::current::force -h
#
shell::git::branch::push::current::force() { _shell::git::core::lazy branch/push_current_force shell::git::branch::push::current::force "$@"; }

# @description Creates a local backup branch pointing to the same commit as the given source branch, without switching HEAD. Sends a Telegram activity notification on success.
#   Loaded on first call from lang/git/branch/backup.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::backup -h
#
shell::git::branch::backup() { _shell::git::core::lazy branch/backup shell::git::branch::backup "$@"; }

# @description Creates a local backup branch of the currently checked-out branch without switching HEAD. Sends a Telegram activity notification on success.
#   Loaded on first call from lang/git/branch/backup_current.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::backup::current -h
#
shell::git::branch::backup::current() { _shell::git::core::lazy branch/backup_current shell::git::branch::backup::current "$@"; }

# @description Renames a local Git branch both locally and on the remote origin, then restores the originally checked-out branch and sends a Telegram notification.
#   Loaded on first call from lang/git/branch/rename.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::rename -h
#
shell::git::branch::rename() { _shell::git::core::lazy branch/rename shell::git::branch::rename "$@"; }

# @description Renames the currently checked-out branch to a new name, both locally and on the remote origin. Delegates entirely to shell::git::branch::rename.
#   Loaded on first call from lang/git/branch/rename_current.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::rename::current -h
#
shell::git::branch::rename::current() { _shell::git::core::lazy branch/rename_current shell::git::branch::rename::current "$@"; }

# @description Presents an fzf picker of all local branches, prompts for a new name via stdin, then delegates to shell::git::branch::rename.
#   Loaded on first call from lang/git/branch/rename_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::rename::fzf -h
#
shell::git::branch::rename::fzf() { _shell::git::core::lazy branch/rename_fzf shell::git::branch::rename::fzf "$@"; }

# @description Lists all local and remote branches with sync-state labels, presents a multi-select picker, then shows an action menu to act on the selected branches using existing shell::git::* functions.
#   Loaded on first call from lang/git/branch/all_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::all::fzf -h
#
shell::git::branch::all::fzf() { _shell::git::core::lazy branch/all_fzf shell::git::branch::all::fzf "$@"; }

# @description Merges a source branch into a target branch with conflict detection and an interactive push step after a successful merge.
#   Loaded on first call from lang/git/branch/merge.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::merge -h
#
shell::git::branch::merge() { _shell::git::core::lazy branch/merge shell::git::branch::merge "$@"; }

# @description Interactively selects source and target branches via fzf, then delegates to shell::git::branch::merge to perform the merge.
#   Loaded on first call from lang/git/branch/merge_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::merge::fzf -h
#
shell::git::branch::merge::fzf() { _shell::git::core::lazy branch/merge_fzf shell::git::branch::merge::fzf "$@"; }

# @description List the local branches that are already merged into the base branch. Candidates for clean-up: the base branch, the branch you are on, the protected names and any branch checked out in a worktree are left out. Report only: nothing is deleted.
#   Loaded on first call from lang/git/branch/merged.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::merged -h
#
shell::git::branch::merged() { _shell::git::core::lazy branch/merged shell::git::branch::merged "$@"; }

# @description Report the local branches whose last commit is older than a number of days. Report only: nothing is deleted. Oldest first. On a terminal the branch names are cyan and the columns are aligned; elsewhere (or with `-q`) each line is
#   Loaded on first call from lang/git/branch/stale.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::stale -h
#
shell::git::branch::stale() { _shell::git::core::lazy branch/stale shell::git::branch::stale "$@"; }

# --- manifest: commit
# @description Fuzzy-pick a commit and print its hash.
#   Loaded on first call from lang/git/commit/pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick -h
#
shell::git::commit::pick() { _shell::git::core::lazy commit/pick shell::git::commit::pick "$@"; }

# @description Create a fixup commit for a picked commit and autosquash it, with a backup ref.
#   Loaded on first call from lang/git/commit/fixup.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::commit::fixup -h
#
shell::git::commit::fixup() { _shell::git::core::lazy commit/fixup shell::git::commit::fixup "$@"; }

# @description Squash a range of commits into one, with a backup ref.
#   Loaded on first call from lang/git/commit/squash.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::commit::squash -h
#
shell::git::commit::squash() { _shell::git::core::lazy commit/squash shell::git::commit::squash "$@"; }

# @description Revert one or several picked commits, in the right order.
#   Loaded on first call from lang/git/commit/revert.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::commit::revert -h
#
shell::git::commit::revert() { _shell::git::core::lazy commit/revert shell::git::commit::revert "$@"; }

# @description Displays a decorated commit graph for a specific branch.
#   Loaded on first call from lang/git/commit/spec.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::spec -h
#
shell::git::commit::spec() { _shell::git::core::lazy commit/spec shell::git::commit::spec "$@"; }

# @description Displays a decorated commit graph for the currently active branch.
#   Loaded on first call from lang/git/commit/spec_current.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::spec::current -h
#
shell::git::commit::spec::current() { _shell::git::core::lazy commit/spec_current shell::git::commit::spec::current "$@"; }

# @description Displays a decorated commit graph across all refs in the current repository.
#   Loaded on first call from lang/git/commit/all.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::all -h
#
shell::git::commit::all() { _shell::git::core::lazy commit/all shell::git::commit::all "$@"; }

# @description Interactively selects a branch via fzf, then displays its commit history.
#   Loaded on first call from lang/git/commit/spec_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::spec::fzf -h
#
shell::git::commit::spec::fzf() { _shell::git::core::lazy commit/spec_fzf shell::git::commit::spec::fzf "$@"; }

# @description Presents a multi-select picker of all commits on a given branch, then prints each selected commit's info to the console and copies it to the clipboard.
#   Loaded on first call from lang/git/commit/spec_search.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::spec::search -h
#
shell::git::commit::spec::search() { _shell::git::core::lazy commit/spec_search shell::git::commit::spec::search "$@"; }

# @description Presents a multi-select picker of all commits on the currently active branch, then prints each selected commit's info to the console and copies it to the clipboard.
#   Loaded on first call from lang/git/commit/spec_search_current.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::spec::search::current -h
#
shell::git::commit::spec::search::current() { _shell::git::core::lazy commit/spec_search_current shell::git::commit::spec::search::current "$@"; }

# @description Presents a multi-select picker of all commits across all refs in the repository, then prints each selected commit's info to the console and copies it to the clipboard.
#   Loaded on first call from lang/git/commit/all_search.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::all::search -h
#
shell::git::commit::all::search() { _shell::git::core::lazy commit/all_search shell::git::commit::all::search "$@"; }

# @description Multi-selects commits from a source branch (or across all refs) via fzf, then cherry-picks the selected commits onto the current branch in chronological order.
#   Loaded on first call from lang/git/commit/pick_local.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::local -h
#
shell::git::commit::pick::local() { _shell::git::core::lazy commit/pick_local shell::git::commit::pick::local "$@"; }

# @description Multi-selects commits from a source branch (or across all refs) via fzf, cherry-picks them onto the current branch in chronological order, then pushes the current branch to the remote via an interactive push strategy picker.
#   Loaded on first call from lang/git/commit/pick_remote.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::remote -h
#
shell::git::commit::pick::remote() { _shell::git::core::lazy commit/pick_remote shell::git::commit::pick::remote "$@"; }

# @description Check commit message template files and report every problem. Run it after adding a template: each rule that a record breaks is printed as `file:line: problem` (for example a type that is not conventional, a
#   Loaded on first call from lang/git/commit/message_validate.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::message::validate -h
#
shell::git::commit::message::validate() { _shell::git::core::lazy commit/message_validate shell::git::commit::message::validate "$@"; }

# @description Copies the commit message templates from the repository to the config directory. `install.sh` and `upgrade.sh` already do this. Run it yourself after editing `src/data/git-commit-messages.txt` in a clone, or after a `git pull`, to see
#   Loaded on first call from lang/git/commit/message_sync.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::message::sync -h
#
shell::git::commit::message::sync() { _shell::git::core::lazy commit/message_sync shell::git::commit::message::sync "$@"; }

# @description Pick a pre-defined commit message from a categorized menu and print it. A two-level fzf menu (category, then message) over the catalog of _shell::git::commit::message::catalog. Meant for scripted or empty commits
#   Loaded on first call from lang/git/commit/message_base.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::message::base -h
#
shell::git::commit::message::base() { _shell::git::core::lazy commit/message_base shell::git::commit::message::base "$@"; }

# @description The prediction engine. Reads `git diff --name-status` lines on stdin and prints the most likely commit messages, best guess first, each as `type[(scope)]|description`.
#   Loaded on first call from lang/git/commit/predict_candidates.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::predict::candidates -h
#
shell::git::commit::predict::candidates() { _shell::git::core::lazy commit/predict_candidates shell::git::commit::predict::candidates "$@"; }

# @description Predicts the commit message from your changes and lets you pick one. Where `sgcf` (shell::git::commit::create) starts from a blank prompt, this starts from the staged diff: it proposes the most likely messages, already
#   Loaded on first call from lang/git/commit/predict.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::predict -h
#
shell::git::commit::predict() { _shell::git::core::lazy commit/predict shell::git::commit::predict "$@"; }

# @description Interactively builds and commits a formatted Git commit message, one step at a time. Every menu has a "← Back" entry (and the text prompts accept `:back`), so a wrong choice is fixed by stepping back instead of aborting.
#   Loaded on first call from lang/git/commit/create.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::create -h
#
shell::git::commit::create() { _shell::git::core::lazy commit/create shell::git::commit::create "$@"; }

# @description Checks out a specific commit hash (detached HEAD). Optionally creates a new branch from that commit. Supports dry-run mode.
#   Loaded on first call from lang/git/commit/checkout.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::checkout -h
#
shell::git::commit::checkout() { _shell::git::core::lazy commit/checkout shell::git::commit::checkout "$@"; }

# @description Presents a multi-select picker of all commits across all refs via fzf, then checks out the first selected commit via shell::git::commit::checkout.
#   Loaded on first call from lang/git/commit/checkout_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::checkout::fzf -h
#
shell::git::commit::checkout::fzf() { _shell::git::core::lazy commit/checkout_fzf shell::git::commit::checkout::fzf "$@"; }

# @description Presents a multi-select picker of all commits across all refs in the repository, then shows an action menu to revert the selected commits with various strategies.
#   Loaded on first call from lang/git/commit/revert_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::revert::fzf -h
#
shell::git::commit::revert::fzf() { _shell::git::core::lazy commit/revert_fzf shell::git::commit::revert::fzf "$@"; }

# @description Interactive commit history browser: selects a commit via fzf, then loops through view-action picks until the user explicitly chooses Exit.
#   Loaded on first call from lang/git/commit/spec_history_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::spec::history::fzf -h
#
shell::git::commit::spec::history::fzf() { _shell::git::core::lazy commit/spec_history_fzf shell::git::commit::spec::history::fzf "$@"; }

# @description Convenience wrapper around shell::git::commit::spec::history::fzf that automatically detects the currently checked-out branch and opens the interactive commit history viewer for it.
#   Loaded on first call from lang/git/commit/spec_history_fzf_current.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::spec::history::fzf::current -h
#
shell::git::commit::spec::history::fzf::current() { _shell::git::core::lazy commit/spec_history_fzf_current shell::git::commit::spec::history::fzf::current "$@"; }

# @description Interactively squashes multiple recent commits into a single commit.
#   Loaded on first call from lang/git/commit/squash_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::squash::fzf -h
#
shell::git::commit::squash::fzf() { _shell::git::core::lazy commit/squash_fzf shell::git::commit::squash::fzf "$@"; }

# @description Amends the most recent commit.
#   Loaded on first call from lang/git/commit/amend.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::amend -h
#
shell::git::commit::amend() { _shell::git::core::lazy commit/amend shell::git::commit::amend "$@"; }

# @description Validates that revisions resolve to commits.
#   Loaded on first call from lang/git/commit/pick_validate.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::validate -h
#
shell::git::commit::pick::validate() { _shell::git::core::lazy commit/pick_validate shell::git::commit::pick::validate "$@"; }

# @description Cherry-picks one or more commits onto the current branch.
#   Loaded on first call from lang/git/commit/pick_apply.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::apply -h
#
shell::git::commit::pick::apply() { _shell::git::core::lazy commit/pick_apply shell::git::commit::pick::apply "$@"; }

# @description Cherry-picks commits without committing them. Applies the changes to the index and working tree and stops, so several commits can be squashed into one commit of your own, or edited first.
#   Loaded on first call from lang/git/commit/pick_no_commit.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::no_commit -h
#
shell::git::commit::pick::no_commit() { _shell::git::core::lazy commit/pick_no_commit shell::git::commit::pick::no_commit "$@"; }

# @description Cherry-picks commits, fast-forwarding when git can. When HEAD is exactly the parent of the commit, the branch is moved to the commit itself (same hash, linear history); otherwise git cherry-picks as
#   Loaded on first call from lang/git/commit/pick_ff.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::ff -h
#
shell::git::commit::pick::ff() { _shell::git::core::lazy commit/pick_ff shell::git::commit::pick::ff "$@"; }

# @description Cherry-picks a merge commit, following the parent you name. `-m` says which parent is the mainline: `1` is the branch the merge was made on (the usual choice), `2` the branch that was merged in. It is required, and
#   Loaded on first call from lang/git/commit/pick_merge.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::merge -h
#
shell::git::commit::pick::merge() { _shell::git::core::lazy commit/pick_merge shell::git::commit::pick::merge "$@"; }

# @description Cherry-picks commits, keeping the ones that were empty. A commit with no changes is normally skipped (git would stop on it); this keeps it, which preserves its message and metadata. `git cherry-pick --allow-empty`.
#   Loaded on first call from lang/git/commit/pick_empty.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::empty -h
#
shell::git::commit::pick::empty() { _shell::git::core::lazy commit/pick_empty shell::git::commit::pick::empty "$@"; }

# @description Cherry-picks commits and records where they came from. Appends a line `(cherry picked from commit <hash>)` to each message, so a backport can be traced to its source. `git cherry-pick -x`.
#   Loaded on first call from lang/git/commit/pick_with_reference.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::with_reference -h
#
shell::git::commit::pick::with_reference() { _shell::git::core::lazy commit/pick_with_reference shell::git::commit::pick::with_reference "$@"; }

# @description Cherry-picks commits with a Signed-off-by trailer. For projects that require the Developer Certificate of Origin. Uses your `user.name` and `user.email`. `git cherry-pick -s`.
#   Loaded on first call from lang/git/commit/pick_signoff.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::signoff -h
#
shell::git::commit::pick::signoff() { _shell::git::core::lazy commit/pick_signoff shell::git::commit::pick::signoff "$@"; }

# @description Cherry-picks a range of commits, oldest first.
#   Loaded on first call from lang/git/commit/pick_range.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::range -h
#
shell::git::commit::pick::range() { _shell::git::core::lazy commit/pick_range shell::git::commit::pick::range "$@"; }

# @description Shows what a commit contains before it is applied.
#   Loaded on first call from lang/git/commit/pick_preview.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::preview -h
#
shell::git::commit::pick::preview() { _shell::git::core::lazy commit/pick_preview shell::git::commit::pick::preview "$@"; }

# @description Checks whether commits already exist on another branch, by patch.
#   Loaded on first call from lang/git/commit/pick_equivalent.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::equivalent -h
#
shell::git::commit::pick::equivalent() { _shell::git::core::lazy commit/pick_equivalent shell::git::commit::pick::equivalent "$@"; }

# @description Shows the state of a cherry-pick in progress.
#   Loaded on first call from lang/git/commit/pick_status.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::status -h
#
shell::git::commit::pick::status() { _shell::git::core::lazy commit/pick_status shell::git::commit::pick::status "$@"; }

# @description Shows the commit git is currently trying to apply. That is the commit `CHERRY_PICK_HEAD` points to, the one that stopped with a conflict. Exit status 1 when there is none.
#   Loaded on first call from lang/git/commit/pick_current.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::current -h
#
shell::git::commit::pick::current() { _shell::git::core::lazy commit/pick_current shell::git::commit::pick::current "$@"; }

# @description Lists the files that are still in conflict. One path per line on stdout, so it can be piped (`... | xargs`). Works for any unresolved merge state, not only a cherry-pick. Exit status 0 means at
#   Loaded on first call from lang/git/commit/pick_conflicts.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::conflicts -h
#
shell::git::commit::pick::conflicts() { _shell::git::core::lazy commit/pick_conflicts shell::git::commit::pick::conflicts "$@"; }

# @description Marks conflicted files as resolved (`git add`).
#   Loaded on first call from lang/git/commit/pick_resolve.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::resolve -h
#
shell::git::commit::pick::resolve() { _shell::git::core::lazy commit/pick_resolve shell::git::commit::pick::resolve "$@"; }

# @description Lists the commits still waiting in a cherry-pick sequence. Read from git's sequencer: the commits that come after the one it is handling (stopped on, or already committed by hand), as
#   Loaded on first call from lang/git/commit/pick_remaining.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::remaining -h
#
shell::git::commit::pick::remaining() { _shell::git::core::lazy commit/pick_remaining shell::git::commit::pick::remaining "$@"; }

# @description Continues a cherry-pick after the conflicts are resolved. Refuses while any file is still in conflict (stage them with shell::git::commit::pick::resolve first). It commits the commit git stopped
#   Loaded on first call from lang/git/commit/pick_continue.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::continue -h
#
shell::git::commit::pick::continue() { _shell::git::core::lazy commit/pick_continue shell::git::commit::pick::continue "$@"; }

# @description Skips the commit git is stopped on and goes on with the sequence. Drops the pick that conflicted (its changes are discarded) and carries on with the commits after it. `git cherry-pick --skip`.
#   Loaded on first call from lang/git/commit/pick_skip.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::skip -h
#
shell::git::commit::pick::skip() { _shell::git::core::lazy commit/pick_skip shell::git::commit::pick::skip "$@"; }

# @description Cancels the cherry-pick in progress and restores the branch. Puts HEAD back where the whole sequence started and drops what it changed, including commits already made by it and any conflict resolution you did.
#   Loaded on first call from lang/git/commit/pick_abort.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::abort -h
#
shell::git::commit::pick::abort() { _shell::git::core::lazy commit/pick_abort shell::git::commit::pick::abort "$@"; }

# @description Stops the cherry-pick but keeps everything as it is now. Forgets the sequence (so a new cherry-pick can start) without touching HEAD, the index or the working tree: whatever was applied stays, conflict markers
#   Loaded on first call from lang/git/commit/pick_quit.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::quit -h
#
shell::git::commit::pick::quit() { _shell::git::core::lazy commit/pick_quit shell::git::commit::pick::quit "$@"; }

# @description Applies commits onto a release or maintenance branch (a backport).
#   Loaded on first call from lang/git/commit/pick_backport.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::backport -h
#
shell::git::commit::pick::backport() { _shell::git::core::lazy commit/pick_backport shell::git::commit::pick::backport "$@"; }

# @description Finds commits with fzf and cherry-picks the ones you select.
#   Loaded on first call from lang/git/commit/pick_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::fzf -h
#
shell::git::commit::pick::fzf() { _shell::git::core::lazy commit/pick_fzf shell::git::commit::pick::fzf "$@"; }

# @description Picks commits from the local branches and cherry-picks them. Like shell::git::commit::pick::fzf, but listing only commits that live on local branches and are not in HEAD. An optional argument narrows the
#   Loaded on first call from lang/git/commit/pick_fzf_local.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::fzf::local -h
#
shell::git::commit::pick::fzf::local() { _shell::git::core::lazy commit/pick_fzf_local shell::git::commit::pick::fzf::local "$@"; }

# @description Picks commits from the remote-tracking branches and cherry-picks them. Like shell::git::commit::pick::fzf, but listing only commits reachable from remote-tracking refs (what the last fetch brought) and not in HEAD. An
#   Loaded on first call from lang/git/commit/pick_fzf_remote.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::fzf::remote -h
#
shell::git::commit::pick::fzf::remote() { _shell::git::core::lazy commit/pick_fzf_remote shell::git::commit::pick::fzf::remote "$@"; }

# @description Picks a local branch first, then the commits to cherry-pick from it. Two steps: choose the source branch (most recently updated first, with a preview of its latest commits), then mark commits from it that are not in
#   Loaded on first call from lang/git/commit/pick_fzf_branch.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::fzf::branch -h
#
shell::git::commit::pick::fzf::branch() { _shell::git::core::lazy commit/pick_fzf_branch shell::git::commit::pick::fzf::branch "$@"; }

# @description Picks commits from the current branch's own history. Lists the history of the current branch, lets you mark commits, then asks which other local branch should receive them and applies them there (the
#   Loaded on first call from lang/git/commit/pick_fzf_current.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::fzf::current -h
#
shell::git::commit::pick::fzf::current() { _shell::git::core::lazy commit/pick_fzf_current shell::git::commit::pick::fzf::current "$@"; }

# @description Picks the commits of a range one by one and cherry-picks the chosen ones. Where shell::git::commit::pick::range applies the whole range, this lists the commits of `A..B` so you can mark only some of them. They are applied oldest
#   Loaded on first call from lang/git/commit/pick_fzf_range.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::fzf::range -h
#
shell::git::commit::pick::fzf::range() { _shell::git::core::lazy commit/pick_fzf_range shell::git::commit::pick::fzf::range "$@"; }

# @description Picks commits with fzf and backports them to a release branch. Three steps, each with a way back: choose the target branch (local or remote-tracking; pass it to skip this step), mark the commits to backport
#   Loaded on first call from lang/git/commit/pick_fzf_backport.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::fzf::backport -h
#
shell::git::commit::pick::fzf::backport() { _shell::git::core::lazy commit/pick_fzf_backport shell::git::commit::pick::fzf::backport "$@"; }

# @description Chooses a conflicted file with fzf and resolves it. Lists the files still in conflict, with a preview of their conflict diff.
#   Loaded on first call from lang/git/commit/pick_fzf_conflicts.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::fzf::conflicts -h
#
shell::git::commit::pick::fzf::conflicts() { _shell::git::core::lazy commit/pick_fzf_conflicts shell::git::commit::pick::fzf::conflicts "$@"; }

# @description Shows the cherry-pick state and asks before continuing it. Prints shell::git::commit::pick::status, then a menu: continue or cancel.
#   Loaded on first call from lang/git/commit/pick_fzf_continue.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::fzf::continue -h
#
shell::git::commit::pick::fzf::continue() { _shell::git::core::lazy commit/pick_fzf_continue shell::git::commit::pick::fzf::continue "$@"; }

# @description Shows the commit that is blocking the cherry-pick and asks before skipping it. Prints the commit being picked, then a menu: skip it or cancel. Skipping discards that commit's changes and carries on with the rest.
#   Loaded on first call from lang/git/commit/pick_fzf_skip.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::fzf::skip -h
#
shell::git::commit::pick::fzf::skip() { _shell::git::core::lazy commit/pick_fzf_skip shell::git::commit::pick::fzf::skip "$@"; }

# @description Shows the cherry-pick state and asks before aborting it. Prints shell::git::commit::pick::status and a reminder of what an abort discards, then a menu: abort or cancel. Cancel is the first-line safety net
#   Loaded on first call from lang/git/commit/pick_fzf_abort.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::commit::pick::fzf::abort -h
#
shell::git::commit::pick::fzf::abort() { _shell::git::core::lazy commit/pick_fzf_abort shell::git::commit::pick::fzf::abort "$@"; }

# --- manifest: stage
# @description Pick files to stage, with staged and unstaged state shown separately.
#   Loaded on first call from lang/git/stage/pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::stage::pick -h
#
shell::git::stage::pick() { _shell::git::core::lazy stage/pick shell::git::stage::pick "$@"; }

# @description Stage hunks interactively with git add -p.
#   Loaded on first call from lang/git/stage/patch.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::stage::patch -h
#
shell::git::stage::patch() { _shell::git::core::lazy stage/patch shell::git::stage::patch "$@"; }

# @description Pick staged files and unstage them.
#   Loaded on first call from lang/git/stage/unstage.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::stage::unstage -h
#
shell::git::stage::unstage() { _shell::git::core::lazy stage/unstage shell::git::stage::unstage "$@"; }

# @description Discard working-tree changes of picked files, after a recoverable snapshot.
#   Loaded on first call from lang/git/stage/discard.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::stage::discard -h
#
shell::git::stage::discard() { _shell::git::core::lazy stage/discard shell::git::stage::discard "$@"; }

# --- manifest: log
# @description Browse history in fzf with preview and key bindings.
#   Loaded on first call from lang/git/log/pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::log::pick -h
#
shell::git::log::pick() { _shell::git::core::lazy log/pick shell::git::log::pick "$@"; }

# @description Search history by message, added/removed string or regex.
#   Loaded on first call from lang/git/log/search.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::log::search -h
#
shell::git::log::search() { _shell::git::core::lazy log/search shell::git::log::search "$@"; }

# @description Show the history of one file, following renames.
#   Loaded on first call from lang/git/log/file.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::log::file -h
#
shell::git::log::file() { _shell::git::core::lazy log/file shell::git::log::file "$@"; }

# @description Print a compact decorated commit graph.
#   Loaded on first call from lang/git/log/graph.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::log::graph -h
#
shell::git::log::graph() { _shell::git::core::lazy log/graph shell::git::log::graph "$@"; }

# @description Blame a file or a line range interactively.
#   Loaded on first call from lang/git/log/blame.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::log::blame -h
#
shell::git::log::blame() { _shell::git::core::lazy log/blame shell::git::log::blame "$@"; }

# @description Explores the history of a file, a function, a line range or a piece of code.
#   Loaded on first call from lang/git/log/history_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::history::fzf -h
#
shell::git::history::fzf() { _shell::git::core::lazy log/history_fzf shell::git::history::fzf "$@"; }

# --- manifest: remote
# @description Sync the current branch with its upstream (fast-forward, merge or rebase).
#   Loaded on first call from lang/git/remote/sync.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::remote::sync -h
#
shell::git::remote::sync() { _shell::git::core::lazy remote/sync shell::git::remote::sync "$@"; }

# @description Compare local branches with their remote counterparts.
#   Loaded on first call from lang/git/remote/compare.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::remote::compare -h
#
shell::git::remote::compare() { _shell::git::core::lazy remote/compare shell::git::remote::compare "$@"; }

# @description Fetch from a picked remote, pruning only when asked.
#   Loaded on first call from lang/git/remote/fetch.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::remote::fetch -h
#
shell::git::remote::fetch() { _shell::git::core::lazy remote/fetch shell::git::remote::fetch "$@"; }

# @description Prune stale remote-tracking branches after a dry-run preview.
#   Loaded on first call from lang/git/remote/prune.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::remote::prune -h
#
shell::git::remote::prune() { _shell::git::core::lazy remote/prune shell::git::remote::prune "$@"; }

# --- manifest: stash
# @description Pick a stash entry and print its reference.
#   Loaded on first call from lang/git/stash/pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::stash::pick -h
#
shell::git::stash::pick() { _shell::git::core::lazy stash/pick shell::git::stash::pick "$@"; }

# @description Save the working tree to a named stash.
#   Loaded on first call from lang/git/stash/save.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::stash::save -h
#
shell::git::stash::save() { _shell::git::core::lazy stash/save shell::git::stash::save "$@"; }

# @description Apply a picked stash and keep it.
#   Loaded on first call from lang/git/stash/apply.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::stash::apply -h
#
shell::git::stash::apply() { _shell::git::core::lazy stash/apply shell::git::stash::apply "$@"; }

# @description Drop a picked stash after a confirmation, printing its hash.
#   Loaded on first call from lang/git/stash/drop.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::stash::drop -h
#
shell::git::stash::drop() { _shell::git::core::lazy stash/drop shell::git::stash::drop "$@"; }

# @description Stashes all changes (tracked and untracked) in the current Git repository with an optional message. Defaults to a timestamped message including the current branch name.
#   Loaded on first call from lang/git/stash/branch_stash.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::stash -h
#
shell::git::branch::stash() { _shell::git::core::lazy stash/branch_stash shell::git::branch::stash "$@"; }

# @description Presents an fzf picker of stashes for the current branch, then removes the selected stash after confirmation.
#   Loaded on first call from lang/git/stash/branch_stash_remove_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::stash::remove::fzf -h
#
shell::git::branch::stash::remove::fzf() { _shell::git::core::lazy stash/branch_stash_remove_fzf shell::git::branch::stash::remove::fzf "$@"; }

# @description Presents an fzf picker of stashes for the current branch for browsing only. No stash is modified — this is a read-only viewer.
#   Loaded on first call from lang/git/stash/branch_stash_preview_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::stash::preview::fzf -h
#
shell::git::branch::stash::preview::fzf() { _shell::git::core::lazy stash/branch_stash_preview_fzf shell::git::branch::stash::preview::fzf "$@"; }

# @description Presents an fzf multi-select picker of stashes for the current branch, then applies each selected stash in order. Continues on individual failures.
#   Loaded on first call from lang/git/stash/branch_stash_apply_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::stash::apply::fzf -h
#
shell::git::branch::stash::apply::fzf() { _shell::git::core::lazy stash/branch_stash_apply_fzf shell::git::branch::stash::apply::fzf "$@"; }

# @description Presents an fzf multi-select picker of the stashes of ALL branches, each line showing the stash's branch and that branch's state (synced, ahead/behind, no-remote, remote-only, deleted), then applies each selected stash. Continues on individual failures.
#   Loaded on first call from lang/git/stash/branch_all_stash_apply_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::all::stash::apply::fzf -h
#
shell::git::branch::all::stash::apply::fzf() { _shell::git::core::lazy stash/branch_all_stash_apply_fzf shell::git::branch::all::stash::apply::fzf "$@"; }

# @description Presents an fzf picker of the stashes of ALL branches, each line showing the stash's branch and that branch's state (synced, ahead/behind, no-remote, remote-only, deleted), then removes the selected stash after confirmation.
#   Loaded on first call from lang/git/stash/branch_all_stash_remove_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::all::stash::remove::fzf -h
#
shell::git::branch::all::stash::remove::fzf() { _shell::git::core::lazy stash/branch_all_stash_remove_fzf shell::git::branch::all::stash::remove::fzf "$@"; }

# @description Presents an fzf picker of the stashes of ALL branches, each line showing the stash's branch and that branch's state (synced, ahead/behind, no-remote, remote-only, deleted), then shows the diff of the selected stash. Read-only: nothing is modified.
#   Loaded on first call from lang/git/stash/branch_all_stash_preview_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::branch::all::stash::preview::fzf -h
#
shell::git::branch::all::stash::preview::fzf() { _shell::git::core::lazy stash/branch_all_stash_preview_fzf shell::git::branch::all::stash::preview::fzf "$@"; }

# --- manifest: repo
# @description Report the health of the repository: state, divergence, branches, stashes, conflicts.
#   Loaded on first call from lang/git/repo/health.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::repo::health -h
#
shell::git::repo::health() { _shell::git::core::lazy repo/health shell::git::repo::health "$@"; }

# @description Print commit, author and date-range statistics from one log pass.
#   Loaded on first call from lang/git/repo/stats.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::repo::stats -h
#
shell::git::repo::stats() { _shell::git::core::lazy repo/stats shell::git::repo::stats "$@"; }

# @description Report object, pack and working-tree sizes.
#   Loaded on first call from lang/git/repo/size.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::repo::size -h
#
shell::git::repo::size() { _shell::git::core::lazy repo/size shell::git::repo::size "$@"; }

# @description Print a compact summary of the repository.
#   Loaded on first call from lang/git/repo/summary.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::repo::summary -h
#
shell::git::repo::summary() { _shell::git::core::lazy repo/summary shell::git::repo::summary "$@"; }

# @description Displays comprehensive statistics for a Git repository — works both for a local clone and for a remote URL (public or private with access). When a URL is supplied the repository is cloned to a temporary directory, stats are
#   Loaded on first call from lang/git/repo/repos_stats.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::repos::stats -h
#
shell::git::repos::stats() { _shell::git::core::lazy repo/repos_stats shell::git::repos::stats "$@"; }

# @description Clones a remote Git repository as a shallow clone (depth 1) into a specified local folder name.
#   Loaded on first call from lang/git/repo/repos_fetch.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::repos::fetch -h
#
shell::git::repos::fetch() { _shell::git::core::lazy repo/repos_fetch shell::git::repos::fetch "$@"; }

# @description Retrieves the latest release tag from a GitHub repository using the GitHub API.
#   Loaded on first call from lang/git/repo/repos_version_latest.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::repos::version::latest -h
#
shell::git::repos::version::latest() { _shell::git::core::lazy repo/repos_version_latest shell::git::repos::version::latest "$@"; }

# --- manifest: flow
# @description Start a feature branch from the base branch.
#   Loaded on first call from lang/git/flow/feature.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::flow::feature -h
#
shell::git::flow::feature() { _shell::git::core::lazy flow/feature shell::git::flow::feature "$@"; }

# @description Start a release branch from the release base.
#   Loaded on first call from lang/git/flow/release.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::flow::release -h
#
shell::git::flow::release() { _shell::git::core::lazy flow/release shell::git::flow::release "$@"; }

# @description Start a hotfix branch from the base branch.
#   Loaded on first call from lang/git/flow/hotfix.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::flow::hotfix -h
#
shell::git::flow::hotfix() { _shell::git::core::lazy flow/hotfix shell::git::flow::hotfix "$@"; }

# @description Integrate the base branch into the current branch (merge or rebase).
#   Loaded on first call from lang/git/flow/sync.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function (`-h` shows its usage).
# @exitcode 0 Success.
# @example
#   shell::git::flow::sync -h
#
shell::git::flow::sync() { _shell::git::core::lazy flow/sync shell::git::flow::sync "$@"; }

# --- manifest: tag
# @description Checks out a specified branch, creates an annotated Git tag on the latest commit, pushes the tag to origin, restores the original branch, and sends a Telegram activity notification via shell::git::telegram::history::send.
#   Loaded on first call from lang/git/tag/create.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::tag::create -h
#
shell::git::tag::create() { _shell::git::core::lazy tag/create shell::git::tag::create "$@"; }

# @description Deletes an annotated or lightweight Git tag both locally and on the remote origin, then sends a Telegram activity notification.
#   Loaded on first call from lang/git/tag/remove.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::tag::remove -h
#
shell::git::tag::remove() { _shell::git::core::lazy tag/remove shell::git::tag::remove "$@"; }

# @description Checks out a specific Git tag into a detached HEAD state. Optionally creates a new branch from the tag. Supports dry-run mode.
#   Loaded on first call from lang/git/tag/checkout.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::tag::checkout -h
#
shell::git::tag::checkout() { _shell::git::core::lazy tag/checkout shell::git::tag::checkout "$@"; }

# @description Presents a picker of all Git tags (local + remote) with origin markers, then checks out the selected tag via shell::git::tag::checkout.
#   Loaded on first call from lang/git/tag/checkout_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::tag::checkout::fzf -h
#
shell::git::tag::checkout::fzf() { _shell::git::core::lazy tag/checkout_fzf shell::git::tag::checkout::fzf "$@"; }

# @description Displays all Git tags in the repository, both local and remote, with origin markers and associated commit metadata.
#   Loaded on first call from lang/git/tag/all.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::tag::all -h
#
shell::git::tag::all() { _shell::git::core::lazy tag/all shell::git::tag::all "$@"; }

# @description Presents a picker of all Git tags (local + remote) with origin markers, then removes the selected tag via shell::git::tag::remove.
#   Loaded on first call from lang/git/tag/remove_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::tag::remove::fzf -h
#
shell::git::tag::remove::fzf() { _shell::git::core::lazy tag/remove_fzf shell::git::tag::remove::fzf "$@"; }

# --- manifest: config
# @description Lists all Git configuration key-value pairs with their origin file.
#   Loaded on first call from lang/git/config/list.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::config::list -h
#
shell::git::config::list() { _shell::git::core::lazy config/list shell::git::config::list "$@"; }

# @description Retrieves the value of a specific Git configuration key.
#   Loaded on first call from lang/git/config/get.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::config::get -h
#
shell::git::config::get() { _shell::git::core::lazy config/get shell::git::config::get "$@"; }

# @description Sets or updates a Git configuration key-value pair.
#   Loaded on first call from lang/git/config/set.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::config::set -h
#
shell::git::config::set() { _shell::git::core::lazy config/set shell::git::config::set "$@"; }

# @description Removes a specific key from the Git configuration.
#   Loaded on first call from lang/git/config/unset.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::config::unset -h
#
shell::git::config::unset() { _shell::git::core::lazy config/unset shell::git::config::unset "$@"; }

# @description Interactively sets up standard user identity and default branch for a scope.
#   Loaded on first call from lang/git/config/user_setup.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::config::user::setup -h
#
shell::git::config::user::setup() { _shell::git::core::lazy config/user_setup shell::git::config::user::setup "$@"; }

# @description Presents an interactive fzf picker to view, edit, or delete Git configurations.
#   Loaded on first call from lang/git/config/fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::config::fzf -h
#
shell::git::config::fzf() { _shell::git::core::lazy config/fzf shell::git::config::fzf "$@"; }

# --- manifest: diff
# @description Browses the changed files of a commit, a range, the staged changes or the uncommitted changes in fzf, and shows the diff of the file under the cursor.
#   Loaded on first call from lang/git/diff/fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::diff::fzf -h
#
shell::git::diff::fzf() { _shell::git::core::lazy diff/fzf shell::git::diff::fzf "$@"; }

# --- manifest: patch
# @description Writes every uncommitted change of the working tree into one `.patch` file: staged changes, unstaged changes and untracked files (binary files included), so the file can be applied to a clean checkout with `git apply`.
#   Loaded on first call from lang/git/patch/create.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::patch::create -h
#
shell::git::patch::create() { _shell::git::core::lazy patch/create shell::git::patch::create "$@"; }

# @description Presents an fzf picker of `.patch` files and applies the chosen one with `git apply <name>.patch`. The preview pane shows the diffstat and the patch itself.
#   Loaded on first call from lang/git/patch/apply_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::patch::apply::fzf -h
#
shell::git::patch::apply::fzf() { _shell::git::core::lazy patch/apply_fzf shell::git::patch::apply::fzf "$@"; }

# --- manifest: isolate
# @description Creates a new branch at a commit of another branch, in an isolated worktree.
#   Loaded on first call from lang/git/isolate/commit.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::isolate::commit -h
#
shell::git::isolate::commit() { _shell::git::core::lazy isolate/commit shell::git::isolate::commit "$@"; }

# @description Retrieves whole files from another branch into a new branch, in an isolated worktree.
#   Loaded on first call from lang/git/isolate/file.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::isolate::file -h
#
shell::git::isolate::file() { _shell::git::core::lazy isolate/file shell::git::isolate::file "$@"; }

# @description Retrieves only chosen lines of a file of another branch into a new branch, as a patch.
#   Loaded on first call from lang/git/isolate/lines.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::isolate::lines -h
#
shell::git::isolate::lines() { _shell::git::core::lazy isolate/lines shell::git::isolate::lines "$@"; }

# @description Persistent interactive session: take commits, files and lines of other branches into ONE isolated branch and worktree, as many times as you like, without touching your checkout.
#   Loaded on first call from lang/git/isolate/isolate.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::isolate -h
#
shell::git::isolate() { _shell::git::core::lazy isolate/isolate shell::git::isolate "$@"; }

# @description Alias of shell::git::isolate, kept for compatibility: the persistent interactive session.
#   Loaded on first call from lang/git/isolate/fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::isolate::fzf -h
#
shell::git::isolate::fzf() { _shell::git::core::lazy isolate/fzf shell::git::isolate::fzf "$@"; }

# --- manifest: open
# @description Opens the current repository, branch, or specific commit in the web browser.
#   Loaded on first call from lang/git/open/browser.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::open::browser -h
#
shell::git::open::browser() { _shell::git::core::lazy open/browser shell::git::open::browser "$@"; }

# --- manifest: notify
# @description Sends a historical GitHub-related message via Telegram using stored configuration keys.
#   Loaded on first call from lang/git/notify/telegram_history_send.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::telegram::history::send -h
#
shell::git::telegram::history::send() { _shell::git::core::lazy notify/telegram_history_send shell::git::telegram::history::send "$@"; }

# --- manifest: manage
# @description Live hub for Git: pick an area, run an action, come back to the list (loop).
#   Loaded on first call from lang/git/manage/fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   shell::git::manage::fzf -h
#
shell::git::manage::fzf() { _shell::git::core::lazy manage/fzf shell::git::manage::fzf "$@"; }

# --- manifest: internal
# Every private helper of the action files: a stub keeps it defined and reachable without loading its file up front.

# @internal
# @description Build and send a structured Telegram notification for a git event. The message is written with `shell::markdown::*` (format `telegram`) and sent as MarkdownV2, so every value is escaped correctly. Layout:
#   Loaded on first call from lang/git/notify/_telegram.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::telegram::notify "$@"
#
_shell::git::telegram::notify() { _shell::git::core::lazy notify/_telegram _shell::git::telegram::notify "$@"; }

# @internal
# @description Emit one display line per stash (every branch), each carrying the branch the stash was made on and that branch's state relative to origin.
#   Loaded on first call from lang/git/stash/_branch.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::branch::all::stash::lines "$@"
#
_shell::git::branch::all::stash::lines() { _shell::git::core::lazy stash/_branch _shell::git::branch::all::stash::lines "$@"; }

# @internal
# @description Quote one argument so a printed command can be pasted back into a shell. Safe words are left as they are; anything else is wrapped in single quotes (an embedded `'` becomes `'\''`). Used for display only: the command itself
#   Loaded on first call from lang/git/commit/_spec.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::spec::quote "$@"
#
_shell::git::commit::spec::quote() { _shell::git::core::lazy commit/_spec _shell::git::commit::spec::quote "$@"; }

# @internal
# @description The one parser behind every commit message template function. Reads the template files in a single `awk` pass: the installed copy `SHELL_GIT_COMMIT_MESSAGES_FILE` (`~/.shell-config/git/git-commit-messages.txt`,
#   Loaded on first call from lang/git/commit/_message.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::message::scan "$@"
#
_shell::git::commit::message::scan() { _shell::git::core::lazy commit/_message _shell::git::commit::message::scan "$@"; }

# @internal
# @description Print the commit message catalog, one record per line: `category|emoji|header|description`.
#   Loaded on first call from lang/git/commit/_message.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::message::catalog "$@"
#
_shell::git::commit::message::catalog() { _shell::git::core::lazy commit/_message _shell::git::commit::message::catalog "$@"; }

# @internal
# @description Read one line of text for a wizard step, with back support. The prompt goes to stderr and the value to stdout, so the function can be used in `$(...)`. Typing `:back` returns `RETURN_BACK`. An empty line keeps
#   Loaded on first call from lang/git/commit/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::input "$@"
#
_shell::git::commit::input() { _shell::git::core::lazy commit/_helpers _shell::git::commit::input "$@"; }

# @internal
# @description Lists the commit types (menu labels) of the interactive commit commands.
#   Loaded on first call from lang/git/commit/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::types "$@"
#
_shell::git::commit::types() { _shell::git::core::lazy commit/_helpers _shell::git::commit::types "$@"; }

# @internal
# @description Tells whether the scope menu applies to a commit type. It does not when SHELL_GIT_COMMIT_SCOPES is empty, or when the header the type is committed with already carries a scope (`WIP` → `chore(wip)`, `dependency` → `build(deps)`):
#   Loaded on first call from lang/git/commit/_scope.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::scope::applies "$@"
#
_shell::git::commit::scope::applies() { _shell::git::core::lazy commit/_scope _shell::git::commit::scope::applies "$@"; }

# @internal
# @description Second menu of shell::git::commit::create: once the type is chosen it lists that type with every scope of SHELL_GIT_COMMIT_SCOPES as a table, one row per line, so it stays readable however long the list gets (type to filter):
#   Loaded on first call from lang/git/commit/_scope.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::scope::pick "$@"
#
_shell::git::commit::scope::pick() { _shell::git::core::lazy commit/_scope _shell::git::commit::scope::pick "$@"; }

# @internal
# @description Joins the parts of a commit message the way Conventional Commits 1.0.0 lays them out: the header, then (each one blank line after the previous part) the optional body and the optional footers.
#   Loaded on first call from lang/git/commit/create.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::compose "$@"
#
_shell::git::commit::compose() { _shell::git::core::lazy commit/create _shell::git::commit::compose "$@"; }

# @internal
# @description Reads the optional body of a commit message: any number of paragraphs (Conventional Commits 1.0.0, rule 7). Type a paragraph on one or more lines; an empty line ends the paragraph, and an empty line where a paragraph would start
#   Loaded on first call from lang/git/commit/create.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::body::read "$@"
#
_shell::git::commit::body::read() { _shell::git::core::lazy commit/create _shell::git::commit::body::read "$@"; }

# @internal
# @description Checks a footer token and prints it in its canonical form. A token is one word with `-` in place of whitespace (`Acked-by`); the exception is `BREAKING CHANGE`, which must be uppercase (rules 9, 15, 16), so `breaking change`
#   Loaded on first call from lang/git/commit/create.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::footer::token "$@"
#
_shell::git::commit::footer::token() { _shell::git::core::lazy commit/create _shell::git::commit::footer::token "$@"; }

# @internal
# @description Prints the emoji code a commit type is committed with. Only looks the emoji up: whether it ends up in the message is decided by _shell::git::commit::emoji::enabled.
#   Loaded on first call from lang/git/commit/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::emoji "$@"
#
_shell::git::commit::emoji() { _shell::git::core::lazy commit/_helpers _shell::git::commit::emoji "$@"; }

# @internal
# @description Tells whether commit messages carry an emoji. The setting is SHELL_GIT_COMMIT_EMOJI (default `false`); `true`, `1`, `yes` and `on` (any case) turn it on. An explicit value in $1 (what `--emoji` and
#   Loaded on first call from lang/git/commit/_emoji.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::emoji::enabled "$@"
#
_shell::git::commit::emoji::enabled() { _shell::git::core::lazy commit/_emoji _shell::git::commit::emoji::enabled "$@"; }

# @internal
# @description Maps a menu label to the Conventional Commits `type[(scope)]` it is committed with: `feat` stays `feat`, `WIP` becomes `chore(wip)`, `dependency` becomes `build(deps)`. A label that is not in SHELL_GIT_COMMIT_TYPES (for
#   Loaded on first call from lang/git/commit/_type.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::type::resolve "$@"
#
_shell::git::commit::type::resolve() { _shell::git::core::lazy commit/_type _shell::git::commit::type::resolve "$@"; }

# @internal
# @description Sends the Telegram activity notification for the commit that was just created, then pushes the current branch (interactive push picker).
#   Loaded on first call from lang/git/commit/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::publish "$@"
#
_shell::git::commit::publish() { _shell::git::core::lazy commit/_helpers _shell::git::commit::publish "$@"; }

# @internal
# @description Guesses the issue reference of the current work from a branch name. Recognises a tracker key (`ABC-123`) or a bare number segment (`feat/123-login` → `#123`, `fix/issue-45` → `#45`). A four-digit number
#   Loaded on first call from lang/git/commit/predict.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::predict::issue "$@"
#
_shell::git::commit::predict::issue() { _shell::git::core::lazy commit/predict _shell::git::commit::predict::issue "$@"; }

# @internal
# @description Builds the message of `sgcf` and `predict` as a Conventional Commits 1.0.0 header: `<type>[(scope)]: [<emoji> ]<description>[ <issue>]`. The type is always the prefix (see _shell::git::commit::type::resolve); the emoji, when it is on,
#   Loaded on first call from lang/git/commit/_predict.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::predict::format "$@"
#
_shell::git::commit::predict::format() { _shell::git::core::lazy commit/_predict _shell::git::commit::predict::format "$@"; }

# @internal
# @description Collects the evidence the smart prediction needs into a directory: `patch` (the change as `git diff -U0 -M`, staged, or the working tree plus the untracked files when nothing is staged; capped in size) and `history`
#   Loaded on first call from lang/git/commit/predict.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::predict::evidence "$@"
#
_shell::git::commit::predict::evidence() { _shell::git::core::lazy commit/predict _shell::git::commit::predict::evidence "$@"; }

# @internal
# @description Turn a git remote URL into the base URL of its web page. Understands the scp-like form (`git@host:owner/repo.git`) and the `https://`, `http://`, `ssh://`, `git://` forms. The result never contains
#   Loaded on first call from lang/git/open/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::open::web_base "$@"
#
_shell::git::open::web_base() { _shell::git::core::lazy open/_helpers _shell::git::open::web_base "$@"; }

# @internal
# @description Name the hosting provider of a web base URL. Taken from the host (`github`, `gitlab`, `bitbucket` anywhere in it, so GitHub Enterprise and self-hosted GitLab work). When the host gives no hint,
#   Loaded on first call from lang/git/open/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::open::provider "$@"
#
_shell::git::open::provider() { _shell::git::core::lazy open/_helpers _shell::git::open::provider "$@"; }

# @internal
# @description Build the web URL of a repository, a branch or a commit.
#   Loaded on first call from lang/git/open/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::open::url "$@"
#
_shell::git::open::url() { _shell::git::core::lazy open/_helpers _shell::git::open::url "$@"; }

# @internal
# @description Choose which git remote to open. Order: the explicit name, then (for a branch) the remote it tracks, then `origin`, then the only remote. Fails when none applies.
#   Loaded on first call from lang/git/open/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::open::remote "$@"
#
_shell::git::open::remote() { _shell::git::core::lazy open/_helpers _shell::git::open::remote "$@"; }

# @internal
# @description Check that the repository is in a state where squashing is safe. Squashing is `git reset --soft` followed by `git commit`, so it refuses to start when that could lose or mix up work:
#   Loaded on first call from lang/git/commit/_squash.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::squash::preflight "$@"
#
_shell::git::commit::squash::preflight() { _shell::git::core::lazy commit/_squash _shell::git::commit::squash::preflight "$@"; }

# @internal
# @description Build the "combined" message for a squash. The full message of the base commit (the one the others are squashed into), then a blank line and one `- <subject>` line per commit folded into it,
#   Loaded on first call from lang/git/commit/_squash.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::squash::message "$@"
#
_shell::git::commit::squash::message() { _shell::git::core::lazy commit/_squash _shell::git::commit::squash::message "$@"; }

# @internal
# @description Put the branch back where it was after a failed squash commit. A soft reset to the old HEAD keeps the index and the working tree as they are. When the squash started from the root commit (no parent), the branch
#   Loaded on first call from lang/git/commit/_squash.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::squash::restore "$@"
#
_shell::git::commit::squash::restore() { _shell::git::core::lazy commit/_squash _shell::git::commit::squash::restore "$@"; }

# @internal
# @description Work out where an amended branch must be pushed. The remote and branch the current branch tracks (the upstream branch name may differ from the local one); without an upstream, `origin` (or the only
#   Loaded on first call from lang/git/commit/_amend.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::amend::push_target "$@"
#
_shell::git::commit::amend::push_target() { _shell::git::core::lazy commit/_amend _shell::git::commit::amend::push_target "$@"; }

# @internal
# @description Validate a value used by the `shell::git::config::*` functions. Kinds:
#   Loaded on first call from lang/git/config/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::config::validate "$@"
#
_shell::git::config::validate() { _shell::git::core::lazy config/_helpers _shell::git::config::validate "$@"; }

# @internal
# @description Check that git exists and that the scope can be used. `local` needs a repository; `global` works anywhere.
#   Loaded on first call from lang/git/config/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::config::preflight "$@"
#
_shell::git::config::preflight() { _shell::git::core::lazy config/_helpers _shell::git::config::preflight "$@"; }

# @internal
# @description Count how many values a key has in one scope. Uses the NUL-terminated form of `git config`, so a value that contains a newline still counts once.
#   Loaded on first call from lang/git/config/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::config::count "$@"
#
_shell::git::config::count() { _shell::git::core::lazy config/_helpers _shell::git::config::count "$@"; }

# @internal
# @description Ask for one line of text, with a default and optional validation. The prompt goes to stderr and the value to stdout (usable in `$(...)`).
#   Loaded on first call from lang/git/config/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::config::prompt "$@"
#
_shell::git::config::prompt() { _shell::git::core::lazy config/_helpers _shell::git::config::prompt "$@"; }

# @internal
# @description Tell whether a cherry-pick (or a multi-commit sequence) is in progress. True when `CHERRY_PICK_HEAD` exists (stopped on a commit) or the sequencer still has a to-do list (stopped between two commits). Paths come from
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::in_progress "$@"
#
_shell::git::commit::pick::in_progress() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::in_progress "$@"; }

# @internal
# @description Check that a new cherry-pick can start. Refuses when: not in a repository; no commit yet; a cherry-pick, merge or revert is already in progress; or (commit mode) there are staged changes,
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::guard "$@"
#
_shell::git::commit::pick::guard() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::guard "$@"; }

# @internal
# @description Decide which of the resolved commits will really be applied. Drops what would leave git stuck half-way (it keeps the repository in "cherry-pick in progress" for a commit that becomes empty):
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::plan "$@"
#
_shell::git::commit::pick::plan() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::plan "$@"; }

# @internal
# @description Print the paths that are still in conflict (unmerged), one per line. Works whenever the index has unmerged entries, not only during a cherry-pick.
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::conflict_files "$@"
#
_shell::git::commit::pick::conflict_files() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::conflict_files "$@"; }

# @internal
# @description Print the sequencer's to-do list as `hash<TAB>subject`, one line per commit. While git is stopped on a commit, that commit is the first line (it is also `CHERRY_PICK_HEAD`). Comment lines are ignored and a `# ` in front of the
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::todo "$@"
#
_shell::git::commit::pick::todo() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::todo "$@"; }

# @internal
# @description Print the full hash git is stopped on (`CHERRY_PICK_HEAD`), if any.
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::head_hash "$@"
#
_shell::git::commit::pick::head_hash() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::head_hash "$@"; }

# @internal
# @description Run `git cherry-pick --continue | --skip | --abort | --quit`. Shared by the four public functions. It checks that a cherry-pick really is in progress (git's own message is unclear otherwise; `--quit` would even
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::control "$@"
#
_shell::git::commit::pick::control() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::control "$@"; }

# @internal
# @description List the branches that can be a source or a target, newest first. Local branches, and optionally remote-tracking ones. The branch you are on and the symbolic `<remote>/HEAD` refs are left out (a symbolic ref's short
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::branches "$@"
#
_shell::git::commit::pick::branches() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::branches "$@"; }

# @internal
# @description List commits for a picker, newest first, as `hash<TAB>coloured line`. Dependency order (`--topo-order`), merge commits left out (a merge needs `-m` and is cherry-picked with shell::git::commit::pick::merge), capped at N.
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::fzf::candidates "$@"
#
_shell::git::commit::pick::fzf::candidates() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::fzf::candidates "$@"; }

# @internal
# @description Order chosen hashes oldest first, by their place in the candidate list. The candidate list is newest first and in dependency order (parents before children when read from the bottom), which is the order a cherry-pick must
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::fzf::oldest_first "$@"
#
_shell::git::commit::pick::fzf::oldest_first() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::fzf::oldest_first "$@"; }

# @internal
# @description Build one fzf action with its argument, e.g. `change-query(text)`. fzf has no escape for the argument, so the first bracket pair that the value does not contain is used (`()`, `[]`, `{}`, `<>`, then symmetric characters).
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::fzf::action "$@"
#
_shell::git::commit::pick::fzf::action() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::fzf::action "$@"; }

# @internal
# @description Turn a picker's saved state into the actions of fzf's `start` event. State lives in `<prefix>.sel` (ids marked, one per line), `<prefix>.query` and `<prefix>.pos` (cursor line, 1-based, in the list the query shows). The
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::fzf::restore "$@"
#
_shell::git::commit::pick::fzf::restore() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::fzf::restore "$@"; }

# @internal
# @description Pick several commits with fzf and print their hashes, oldest first. Multi-select (Tab marks, without moving the cursor), with a preview of the highlighted commit on the right. The hashes come back in dependency order
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::fzf::choose "$@"
#
_shell::git::commit::pick::fzf::choose() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::fzf::choose "$@"; }

# @internal
# @description Pick commits with fzf, choose how to apply them, and apply them onto HEAD. The shared engine of shell::git::commit::pick::fzf and its `local`, `remote`, `branch` and `range` variants. Flow, every step with a way back:
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::fzf::engine "$@"
#
_shell::git::commit::pick::fzf::engine() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::fzf::engine "$@"; }

# @internal
# @description List the branches that can be a source: local and remote-tracking, one row each, newest first. Same rules as _shell::git::commit::pick::branches (the branch you are on and the symbolic `<remote>/HEAD` refs are left out), but every row keeps the FULL
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::fzf::sources "$@"
#
_shell::git::commit::pick::fzf::sources() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::fzf::sources "$@"; }

# @internal
# @description List the files changed by the commits of a log, one row per (commit, file). Rows `id<TAB>display<TAB>path`, grouped by path (so the commits that touch a file sit together, newest first) and then stripped of the path column. The id
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::fzf::file_rows "$@"
#
_shell::git::commit::pick::fzf::file_rows() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::fzf::file_rows "$@"; }

# @internal
# @description Decode the path part of a file row id (`\001` → newline, `\002` → tab).
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::fzf::file_decode "$@"
#
_shell::git::commit::pick::fzf::file_decode() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::fzf::file_decode "$@"; }

# @internal
# @description The interactive workflow of shell::git::commit::pick::fzf without arguments. Source branch → mode (by commit / by files) → picker → action. Every stage has a way back, ESC cancels, and Ctrl-T in a picker flips to the other mode.
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::fzf::flow "$@"
#
_shell::git::commit::pick::fzf::flow() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::fzf::flow "$@"; }

# @internal
# @description Parse the options every picker shares: `-n`, `-c <N>` and `-h`. Sets `fzf_dry_run` and `fzf_count` in the caller (the callers declare them) and leaves the remaining arguments in `fzf_rest` (a newline-separated string).
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::fzf::parse "$@"
#
_shell::git::commit::pick::fzf::parse() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::fzf::parse "$@"; }

# @internal
# @description Resolve the target of shell::git::diff::fzf into `git diff` arguments, one per line. A commit becomes `<parent> <commit>` (the empty tree stands in for a root commit, because `<commit>^!` is not reliable there), a range is passed as it is.
#   Loaded on first call from lang/git/diff/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::diff::target "$@"
#
_shell::git::diff::target() { _shell::git::core::lazy diff/_helpers _shell::git::diff::target "$@"; }

# @internal
# @description Succeeds when a repository path is safe to pass to git: relative, no `..`, no leading dash, no control characters.
#   Loaded on first call from lang/git/isolate/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::valid_path "$@"
#
_shell::git::isolate::valid_path() { _shell::git::core::lazy isolate/_helpers _shell::git::isolate::valid_path "$@"; }

# @internal
# @description Resolves a ref or commit-ish to a full commit id.
#   Loaded on first call from lang/git/isolate/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::resolve "$@"
#
_shell::git::isolate::resolve() { _shell::git::core::lazy isolate/_helpers _shell::git::isolate::resolve "$@"; }

# @internal
# @description Turns free text into a branch/directory-safe slug (lowercase, `[a-z0-9._-]`, at most 32 characters).
#   Loaded on first call from lang/git/isolate/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::slug "$@"
#
_shell::git::isolate::slug() { _shell::git::core::lazy isolate/_helpers _shell::git::isolate::slug "$@"; }

# @internal
# @description Prints a local branch name that does not exist yet (`name`, `name-2`, `name-3`, ...).
#   Loaded on first call from lang/git/isolate/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::unique_branch "$@"
#
_shell::git::isolate::unique_branch() { _shell::git::core::lazy isolate/_helpers _shell::git::isolate::unique_branch "$@"; }

# @internal
# @description Prints a snapshot hash of the state the user cares about, read-only (optional locks off): HEAD, the checked-out branch, every ref, the index (`ls-files -s`), the status, the CONTENT hash of every modified and untracked file, both diffs, the stash list and the linked worktrees.
#   Loaded on first call from lang/git/isolate/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::fingerprint "$@"
#
_shell::git::isolate::fingerprint() { _shell::git::core::lazy isolate/_helpers _shell::git::isolate::fingerprint "$@"; }

# @internal
# @description Common pre-flight: inside a non-bare repository that has a commit and supports worktrees.
#   Loaded on first call from lang/git/isolate/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::guard "$@"
#
_shell::git::isolate::guard() { _shell::git::core::lazy isolate/_helpers _shell::git::isolate::guard "$@"; }

# @internal
# @description Prints a command via shell::logger::command_clip with every word shell-quoted (dry-run helper).
#   Loaded on first call from lang/git/isolate/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::show "$@"
#
_shell::git::isolate::show() { _shell::git::core::lazy isolate/_helpers _shell::git::isolate::show "$@"; }

# @internal
# @description Removes what a failed call created: its worktree and its branch. Both names were verified free before the call, so nothing pre-existing is ever touched.
#   Loaded on first call from lang/git/isolate/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::rollback "$@"
#
_shell::git::isolate::rollback() { _shell::git::core::lazy isolate/_helpers _shell::git::isolate::rollback "$@"; }

# @internal
# @description Chooses the new branch and worktree directory, then creates them (or prints the command in dry-run). On success sets `_SHELL_GIT_ISOLATE_WT_BRANCH` and `_SHELL_GIT_ISOLATE_WT_DIR`.
#   Loaded on first call from lang/git/isolate/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::open "$@"
#
_shell::git::isolate::open() { _shell::git::core::lazy isolate/_helpers _shell::git::isolate::open "$@"; }

# @internal
# @description Compares the repository fingerprint with the one taken before and reports the result.
#   Loaded on first call from lang/git/isolate/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::finish "$@"
#
_shell::git::isolate::finish() { _shell::git::core::lazy isolate/_helpers _shell::git::isolate::finish "$@"; }

# @internal
# @description Validates a line-range spec against the number of lines of the file and normalises it. Accepts `N` and `A-B` items separated by commas or spaces. Rejects invalid items, ranges outside `1..total`, and overlapping or duplicated ranges.
#   Loaded on first call from lang/git/isolate/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::ranges "$@"
#
_shell::git::isolate::ranges() { _shell::git::core::lazy isolate/_helpers _shell::git::isolate::ranges "$@"; }

# @internal
# @description Builds a zero-context patch (HEAD -> source) containing only the selected source lines. A hunk whose added lines are all selected is applied whole (including the lines it replaces); a partly selected hunk applies only the selected added lines and keeps the old lines; a hunk with
#   Loaded on first call from lang/git/isolate/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::patch "$@"
#
_shell::git::isolate::patch() { _shell::git::core::lazy isolate/_helpers _shell::git::isolate::patch "$@"; }

# @internal
# @description Succeeds while the destination worktree is still usable: it exists, is a worktree other than the original, and still has the destination branch checked out.
#   Loaded on first call from lang/git/isolate/_session.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::session::alive "$@"
#
_shell::git::isolate::session::alive() { _shell::git::core::lazy isolate/_session _shell::git::isolate::session::alive "$@"; }

# @internal
# @description Compares the original repository with the fingerprint taken before the session. On a difference the session is marked unsafe.
#   Loaded on first call from lang/git/isolate/_session.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::session::verify "$@"
#
_shell::git::isolate::session::verify() { _shell::git::core::lazy isolate/_session _shell::git::isolate::session::verify "$@"; }

# @internal
# @description Interactive choice of source branch and target strategy (Back steps back one screen). Sets `_SHELL_GIT_ISOLATE_S_SRC/SRCSHA/STRATEGY/PARENT/START/BRANCH_OPT/LABEL`.
#   Loaded on first call from lang/git/isolate/_session.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::session::choose "$@"
#
_shell::git::isolate::session::choose() { _shell::git::core::lazy isolate/_session _shell::git::isolate::session::choose "$@"; }

# @internal
# @description The persistent action loop: Pick Files / Pick Commit / Pick Lines / Switch Source Branch / Back. An action ending in success, cancellation, "nothing to do" or a recoverable failure returns to the menu; only Back, ESC, an unavailable destination or a changed original state end the loop.
#   Loaded on first call from lang/git/isolate/_session.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::session::loop "$@"
#
_shell::git::isolate::session::loop() { _shell::git::core::lazy isolate/_session _shell::git::isolate::session::loop "$@"; }

# @internal
# @description Lists local and remote branches (newest first, current one marked, date and subject) with a history preview, and prints the chosen branch name.
#   Loaded on first call from lang/git/isolate/_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::fzf::branch "$@"
#
_shell::git::isolate::fzf::branch() { _shell::git::core::lazy isolate/_fzf _shell::git::isolate::fzf::branch "$@"; }

# @internal
# @description Picks the target strategy of a session.
#   Loaded on first call from lang/git/isolate/_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::fzf::strategy "$@"
#
_shell::git::isolate::fzf::strategy() { _shell::git::core::lazy isolate/_fzf _shell::git::isolate::fzf::strategy "$@"; }

# @internal
# @description The persistent action menu. Its preview shows the destination (branch, worktree, applied commits).
#   Loaded on first call from lang/git/isolate/_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::fzf::menu "$@"
#
_shell::git::isolate::fzf::menu() { _shell::git::core::lazy isolate/_fzf _shell::git::isolate::fzf::menu "$@"; }

# @internal
# @description Lists the commits of the source (newest 500: short hash, date, author, subject) with a `git show` preview (changed files and diff) and prints the chosen full commit id.
#   Loaded on first call from lang/git/isolate/_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::fzf::commit "$@"
#
_shell::git::isolate::fzf::commit() { _shell::git::core::lazy isolate/_fzf _shell::git::isolate::fzf::commit "$@"; }

# @internal
# @description Lists the files of the source; those that differ from the DESTINATION worktree come first (`≠`), identical ones are marked `=`. The preview is the diff against the destination.
#   Loaded on first call from lang/git/isolate/_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::fzf::files "$@"
#
_shell::git::isolate::fzf::files() { _shell::git::core::lazy isolate/_fzf _shell::git::isolate::fzf::files "$@"; }

# @internal
# @description Shows the numbered lines of a file of the source and prints the chosen line numbers as a range spec (contiguous lines are merged: 3 4 5 9 -> 3-5,9-9). The preview is the diff against the destination.
#   Loaded on first call from lang/git/isolate/_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::fzf::lines "$@"
#
_shell::git::isolate::fzf::lines() { _shell::git::core::lazy isolate/_fzf _shell::git::isolate::fzf::lines "$@"; }

# @internal
# @description Describe the repository and, optionally, a file inside it. Resolves a relative or absolute path to a path relative to the repository root, checks that the file is (or was) part of the repository, and names the branch (`(detached at <hash>)`
#   Loaded on first call from lang/git/log/history_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::history::context "$@"
#
_shell::git::history::context() { _shell::git::core::lazy log/history_fzf _shell::git::history::context "$@"; }

# @internal
# @description Normalize and validate a history scope. Types: `repo` (every commit), `file`, `function`, `lines`, `search` (git -S: commits that changed the NUMBER of occurrences of a string) and `regex` (git -G: commits whose diff
#   Loaded on first call from lang/git/log/history_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::history::scope "$@"
#
_shell::git::history::scope() { _shell::git::core::lazy log/history_fzf _shell::git::history::scope "$@"; }

# @internal
# @description Turn a function name into the `-L` argument of `git log`. The single place that knows how a function is located. It uses Git's own funcname patterns (`:<name>:<file>`), which are line based, not AST based: renamed functions are
#   Loaded on first call from lang/git/log/_history.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::history::function::resolve "$@"
#
_shell::git::history::function::resolve() { _shell::git::core::lazy log/_history _shell::git::history::function::resolve "$@"; }

# @internal
# @description Retrieves the commits of a scope as normalized commit records. Records are newest first, one per line, fields separated by US (see the file header for the field list). A function that no longer exists at HEAD is looked up from the commit before
#   Loaded on first call from lang/git/log/history_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::history::log "$@"
#
_shell::git::history::log() { _shell::git::core::lazy log/history_fzf _shell::git::history::log "$@"; }

# @internal
# @description Brings the remote's commits into the local clone, silently, so the history covers what was pushed by others.
#   Loaded on first call from lang/git/log/history_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::history::sync "$@"
#
_shell::git::history::sync() { _shell::git::core::lazy log/history_fzf _shell::git::history::sync "$@"; }

# @internal
# @description Calculates the statistics of a set of commit records for the dashboard. Only what the records say is counted, so the numbers describe the selected scope: for a function or a line range they are the lines of that function or range, not of the commit.
#   Loaded on first call from lang/git/log/history_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::history::stats "$@"
#
_shell::git::history::stats() { _shell::git::core::lazy log/history_fzf _shell::git::history::stats "$@"; }

# @internal
# @description Renders the history dashboard: repository, scope and totals. A rounded box on a terminal that is wide enough; a plain list when the width is under 44 columns. Long paths are shortened from the left. Colours only with `--color`.
#   Loaded on first call from lang/git/log/history_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::history::dashboard "$@"
#
_shell::git::history::dashboard() { _shell::git::core::lazy log/history_fzf _shell::git::history::dashboard "$@"; }

# @internal
# @description Renders commit records as a vertical timeline, or as fzf rows. Default output: one block per commit, newest first:
#   Loaded on first call from lang/git/log/history_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::history::timeline "$@"
#
_shell::git::history::timeline() { _shell::git::core::lazy log/history_fzf _shell::git::history::timeline "$@"; }

# @internal
# @description Show standard input in a pager that waits (`less -R`, or $PAGER), or just print it when stdout is not a terminal. Short output must not vanish when fzf redraws.
#   Loaded on first call from lang/git/log/_history.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::history::page "$@"
#
_shell::git::history::page() { _shell::git::core::lazy log/_history _shell::git::history::page "$@"; }

# @internal
# @description Print a commit's header, then the part of it that belongs to the scope. Function and line scopes use `git log -L` limited to that commit, which shows only the hunks of the selected lines. When Git cannot resolve the scope at that commit (the commit
#   Loaded on first call from lang/git/log/_history.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::history::show "$@"
#
_shell::git::history::show() { _shell::git::core::lazy log/_history _shell::git::history::show "$@"; }

# @internal
# @description Inspects one commit of the history in a pager. Shows the header (hashes, parents, author, date, message) and the diff that belongs to the scope, or the whole commit with `full`; `blame` shows the lines of the scope as they were at
#   Loaded on first call from lang/git/log/history_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::history::inspect "$@"
#
_shell::git::history::inspect() { _shell::git::core::lazy log/history_fzf _shell::git::history::inspect "$@"; }

# @internal
# @description Picks what to explore, step by step: a file, then how to follow it. Step 1 — pick a file (or the whole repository). Step 2 — pick the scope: file history, function history (a function chosen from the file, or typed), line range, or a code search.
#   Loaded on first call from lang/git/log/history_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::history::pick "$@"
#
_shell::git::history::pick() { _shell::git::core::lazy log/history_fzf _shell::git::history::pick "$@"; }

# @internal
# @description Resolve the base branch of the repository: the one other branches are compared with. Order: `SHELL_GIT_BASE_BRANCH`, the branch `origin/HEAD` points at, then the first of `main`, `master`, `develop` that exists locally. Never hardcodes a name that does not exist.
#   Loaded on first call from lang/git/branch/merged.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::branch::base "$@"
#
_shell::git::branch::base() { _shell::git::core::lazy branch/merged _shell::git::branch::base "$@"; }

# @internal
# @description Multi-select picker over `id<TAB>display` rows that keeps its state between visits.
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::fzf::rows "$@"
#
_shell::git::commit::pick::fzf::rows() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::fzf::rows "$@"; }

# @internal
# @description Show the chosen commits, ask how to apply them, and apply them onto HEAD.
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::fzf::actions "$@"
#
_shell::git::commit::pick::fzf::actions() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::fzf::actions "$@"; }

# @internal
# @description The pick → action loop of _shell::git::commit::pick::fzf::engine.
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::fzf::engine_loop "$@"
#
_shell::git::commit::pick::fzf::engine_loop() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::fzf::engine_loop "$@"; }

# @internal
# @description Apply only the chosen files of the chosen commits onto the working tree and index.
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::fzf::files_apply "$@"
#
_shell::git::commit::pick::fzf::files_apply() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::fzf::files_apply "$@"; }

# @internal
# @description Show the chosen files, ask what to do with them, and apply them.
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::fzf::files_actions "$@"
#
_shell::git::commit::pick::fzf::files_actions() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::fzf::files_actions "$@"; }

# @internal
# @description The stage machine of _shell::git::commit::pick::fzf::flow.
#   Loaded on first call from lang/git/commit/_pick.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::pick::fzf::flow_loop "$@"
#
_shell::git::commit::pick::fzf::flow_loop() { _shell::git::core::lazy commit/_pick _shell::git::commit::pick::fzf::flow_loop "$@"; }

# @internal
# @description Reads one footer of a commit message and prints it as `Token: value`.
#   Loaded on first call from lang/git/commit/create.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::commit::footer::read "$@"
#
_shell::git::commit::footer::read() { _shell::git::core::lazy commit/create _shell::git::commit::footer::read "$@"; }

# @internal
# @description Runs fzf over `display<TAB>key` rows from stdin plus a "← Back" row, and prints the keys.
#   Loaded on first call from lang/git/isolate/_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::fzf::rows "$@"
#
_shell::git::isolate::fzf::rows() { _shell::git::core::lazy isolate/_fzf _shell::git::isolate::fzf::rows "$@"; }

# @internal
# @description Runs git inside the session's isolated worktree (hooks off, literal pathspecs). It refuses to run when the worktree is unset or is the original repository, so no write can ever reach the original working tree.
#   Loaded on first call from lang/git/isolate/_session.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::session::wt "$@"
#
_shell::git::isolate::session::wt() { _shell::git::core::lazy isolate/_session _shell::git::isolate::session::wt "$@"; }

# @internal
# @description Re-resolves the session's source ref to a commit id; warns when it moved.
#   Loaded on first call from lang/git/isolate/_session.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::session::source_sha "$@"
#
_shell::git::isolate::session::source_sha() { _shell::git::core::lazy isolate/_session _shell::git::isolate::session::source_sha "$@"; }

# @internal
# @description Discards whatever a failed action left in the DESTINATION worktree (`reset --hard HEAD` there), restoring the state after the previous action. Never touches the original repository.
#   Loaded on first call from lang/git/isolate/_session.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::session::revert "$@"
#
_shell::git::isolate::session::revert() { _shell::git::core::lazy isolate/_session _shell::git::isolate::session::revert "$@"; }

# @internal
# @description Commits what is staged in the destination worktree as one action of the session.
#   Loaded on first call from lang/git/isolate/_session.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::session::commit "$@"
#
_shell::git::isolate::session::commit() { _shell::git::core::lazy isolate/_session _shell::git::isolate::session::commit "$@"; }

# @internal
# @description Succeeds when no parent directory of a destination path is a symlink (a link could point back into the original working tree).
#   Loaded on first call from lang/git/isolate/_session.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::session::safe_dest "$@"
#
_shell::git::isolate::session::safe_dest() { _shell::git::core::lazy isolate/_session _shell::git::isolate::session::safe_dest "$@"; }

# @internal
# @description Pick Files: choose files of the source, preview the diff against the DESTINATION, confirm, apply them in the destination worktree and commit them there as one action.
#   Loaded on first call from lang/git/isolate/_session.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::session::act::files "$@"
#
_shell::git::isolate::session::act::files() { _shell::git::core::lazy isolate/_session _shell::git::isolate::session::act::files "$@"; }

# @internal
# @description Pick Commit: choose a commit of the source, preview it and apply ITS CHANGES onto the existing destination branch (`cherry-pick --no-commit`, then a commit that keeps the original message and author). It never recreates the destination. Merge commits are refused (ambiguous parent); a
#   Loaded on first call from lang/git/isolate/_session.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::session::act::commit "$@"
#
_shell::git::isolate::session::act::commit() { _shell::git::core::lazy isolate/_session _shell::git::isolate::session::act::commit "$@"; }

# @internal
# @description Pick Lines: choose a file and lines of the source, preview the patch against the DESTINATION content, confirm, apply only those lines (`git apply --unidiff-zero --index` in the destination) and commit them there. Invalid, empty, out-of-range and overlapping selections, binary files and lines
#   Loaded on first call from lang/git/isolate/_session.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::session::act::lines "$@"
#
_shell::git::isolate::session::act::lines() { _shell::git::core::lazy isolate/_session _shell::git::isolate::session::act::lines "$@"; }

# @internal
# @description Switch Source Branch: pick another source. Only the session's source reference changes; the destination branch, the worktree and everything already applied are kept.
#   Loaded on first call from lang/git/isolate/_session.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::isolate::session::act::switch "$@"
#
_shell::git::isolate::session::act::switch() { _shell::git::core::lazy isolate/_session _shell::git::isolate::session::act::switch "$@"; }

# @internal
# @description The arguments of the `git log` that retrieves a scope, one per line (without `git`).
#   Loaded on first call from lang/git/log/history_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::history::log::args "$@"
#
_shell::git::history::log::args() { _shell::git::core::lazy log/history_fzf _shell::git::history::log::args "$@"; }

# @internal
# @description Whole-commit numbers for a list of commits, in one `git log --no-walk` call.
#   Loaded on first call from lang/git/log/history_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::history::log::whole "$@"
#
_shell::git::history::log::whole() { _shell::git::core::lazy log/history_fzf _shell::git::history::log::whole "$@"; }

# @internal
# @description Appends the branch of every commit record as field 16.
#   Loaded on first call from lang/git/log/history_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::history::branches "$@"
#
_shell::git::history::branches() { _shell::git::core::lazy log/history_fzf _shell::git::history::branches "$@"; }

# @internal
# @description The terminal width to draw for: `--width`, else COLUMNS, else `tput cols`, else 80.
#   Loaded on first call from lang/git/log/history_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::history::width "$@"
#
_shell::git::history::width() { _shell::git::core::lazy log/history_fzf _shell::git::history::width "$@"; }

# @internal
# @description Cut a string to a length, with an ellipsis. A path keeps its tail.
#   Loaded on first call from lang/git/log/history_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::history::fit "$@"
#
_shell::git::history::fit() { _shell::git::core::lazy log/history_fzf _shell::git::history::fit "$@"; }

# @internal
# @description Print one row of the dashboard box: text padded to the inner width, then the border.
#   Loaded on first call from lang/git/log/history_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::history::dashboard::row "$@"
#
_shell::git::history::dashboard::row() { _shell::git::core::lazy log/history_fzf _shell::git::history::dashboard::row "$@"; }

# @internal
# @description Pick the tool that colours a diff: `delta`, else `bat`, else Git's own colours.
#   Loaded on first call from lang/git/log/history_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::history::highlighter "$@"
#
_shell::git::history::highlighter() { _shell::git::core::lazy log/history_fzf _shell::git::history::highlighter "$@"; }

# @internal
# @description Build the fzf preview command of a history: commit header, scope summary, diff.
#   Loaded on first call from lang/git/log/history_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::history::preview::command "$@"
#
_shell::git::history::preview::command() { _shell::git::core::lazy log/history_fzf _shell::git::history::preview::command "$@"; }

# @internal
# @description Candidate function names of a file, for the interactive picker.
#   Loaded on first call from lang/git/log/history_fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::history::function::candidates "$@"
#
_shell::git::history::function::candidates() { _shell::git::core::lazy log/history_fzf _shell::git::history::function::candidates "$@"; }

# @internal
# @description Writes one preview file per Git area (`<dir>/git.<area>`) from the current repository state.
#   Loaded on first call from lang/git/manage/fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::manage::previews "$@"
#
_shell::git::manage::previews() { _shell::git::core::lazy manage/fzf _shell::git::manage::previews "$@"; }

# @internal
# @description The loop of shell::git::manage::fzf: area list -> action menu -> list.
#   Loaded on first call from lang/git/manage/fzf.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::manage::loop "$@"
#
_shell::git::manage::loop() { _shell::git::core::lazy manage/fzf _shell::git::manage::loop "$@"; }

# @internal
# @description Percent-encode a URL path, keeping `/` as the separator.
#   Loaded on first call from lang/git/open/_helpers.sh; see that file for the full documentation.
# @arg $@ string Arguments of the function.
# @exitcode 0 Success.
# @example
#   _shell::git::open::encode_path "$@"
#
_shell::git::open::encode_path() { _shell::git::core::lazy open/_helpers _shell::git::open::encode_path "$@"; }
