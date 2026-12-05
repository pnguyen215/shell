#!/usr/bin/env bash
# @file alias/alias.sh
# @brief Short aliases for the most used functions.
# @description
#   Aliases are not functions, so shdoc does not process them. Each alias maps to
#   a documented shell::* function. Append `-n` to most of them for a dry run.

# ////////////////////
# Shell basic aliases
# ///////////////////

alias sve="shell::version"
alias sup="shell::upgrade"
alias sfn="shell::function::explore" # explore the shell:: functions (fzf; plain list without it)
alias sfl="shell::function::list"    # list the shell:: functions
alias sfi="shell::function::info"    # show how to use one function
alias sac="shell::conf::key::add"
alias sgc="shell::conf::key::get::fzf"
alias snv="shell::bookmark::list::up::fzf"             # list bookmarks with fzf
alias sre-boo="shell::bookmark::rename::fzf"           # rename bookmark
alias sre-boo-n="shell::bookmark::rename::fzf -n"      # rename bookmark with dry mode
alias srm-boo="shell::bookmark::remove::fzf"           # remove bookmark
alias srm-boo-n="shell::bookmark::remove::fzf -n"      # remove bookmark with dry mode
alias sec='shell::fs::browse "$SHELL_CONFIG_DIR"'      # edit shell config
alias sec-n='shell::fs::browse -n "$SHELL_CONFIG_DIR"' # edit shell config with dry mode
alias srd="shell::bookmark::rename_dir::fzf"           # rename dir base bookmark
alias srd-n="shell::bookmark::rename_dir::fzf -n"      # rename dir base bookmark with dry mode
alias ser="shell::fs::browse"                          # edit file with default editor
alias ser-n="shell::fs::browse -n"                     # edit file with default editor in dry mode

# ///////////////////
# Shell git aliases
# //////////////////

# shell::git::repos::stats
alias sgrs="shell::git::repos::stats"
alias sgrs-n="shell::git::repos::stats -n"
alias sgrst="shell::git::repos::stats"
alias sgrst-n="shell::git::repos::stats -n"
alias sgrstat="shell::git::repos::stats"
alias sgrstat-n="shell::git::repos::stats -n"
alias sgrstats="shell::git::repos::stats"
alias sgrstats-n="shell::git::repos::stats -n"
alias sgrepostats="shell::git::repos::stats"
alias sgrepostats-n="shell::git::repos::stats -n"

# shell::git::repos::fetch
alias sgreposf="shell::git::repos::fetch"
alias sgreposf-n="shell::git::repos::fetch -n"
alias sgrf="shell::git::repos::fetch"
alias sgrf-n="shell::git::repos::fetch -n"

# shell::git::repos::version::latest
alias sgrvl="shell::git::repos::version::latest"
alias sgrvl-n="shell::git::repos::version::latest -n"

# shell::git::branch::all::fzf
alias sgbaf="shell::git::branch::all::fzf"
alias sgbx="shell::git::branch::all::fzf"

# shell::git::branch::checkout
alias sgfb="shell::git::branch::checkout"
alias sgfb-n="shell::git::branch::checkout -n"

# shell::git::branch::checkout::current
alias sgfbc="shell::git::branch::checkout::current"
alias sgfbc-n="shell::git::branch::checkout::current -n"

# shell::git::branch::create
alias sgcb="shell::git::branch::create"
alias sgcb-n="shell::git::branch::create -n"

# shell::git::branch::remove
alias sgrmb="shell::git::branch::remove"
alias sgrmb-n="shell::git::branch::remove -n"

# shell::git::branch::backup
alias sgbb="shell::git::branch::backup"
alias sgbb-n="shell::git::branch::backup -n"

# shell::git::branch::backup::current
alias sgbbc="shell::git::branch::backup::current"
alias sgbbc-n="shell::git::branch::backup::current -n"

# shell::git::branch::rename
alias sgbr="shell::git::branch::rename"
alias sgbr-n="shell::git::branch::rename -n"

# shell::git::branch::rename::current
alias sgbrc="shell::git::branch::rename::current"
alias sgbrc-n="shell::git::branch::rename::current -n"

# shell::git::branch::rename::fzf
alias sgbrf="shell::git::branch::rename::fzf"
alias sgbrf-n="shell::git::branch::rename::fzf -n"

# shell::git::branch::sync
alias sgbs="shell::git::branch::sync"
alias sgbs-n="shell::git::branch::sync -n"

# shell::git::branch::push
alias sgpush="shell::git::branch::push"
alias sgpush-n="shell::git::branch::push -n"
alias sgpb="shell::git::branch::push"
alias sgpb-n="shell::git::branch::push -n"

# shell::git::branch::push::current
alias sgbpc="shell::git::branch::push::current"
alias sgbpc-n="shell::git::branch::push::current -n"
alias sgpushc="shell::git::branch::push::current"
alias sgpushc-n="shell::git::branch::push::current -n"

# shell::git::branch::push::current::force
alias sgbpcf="shell::git::branch::push::current::force"
alias sgbpcf-n="shell::git::branch::push::current::force -n"
alias sgpushcf="shell::git::branch::push::current::force"
alias sgpushcf-n="shell::git::branch::push::current::force -n"
alias sgpf="shell::git::branch::push::current::force"

# shell::git::branch::merge
alias sgm="shell::git::branch::merge"
alias sgm-n="shell::git::branch::merge -n"
alias sgmerge="shell::git::branch::merge"
alias sgmerge-n="shell::git::branch::merge -n"

# shell::git::branch::merge::fzf
alias sgmf="shell::git::branch::merge::fzf"
alias sgmf-n="shell::git::branch::merge::fzf -n"
alias sgmergef="shell::git::branch::merge::fzf"
alias sgmergef-n="shell::git::branch::merge::fzf -n"

# shell::git::branch::stash
alias sgstsh="shell::git::branch::stash"
alias sgstsh-n="shell::git::branch::stash -n"
alias sgstash="shell::git::branch::stash"
alias sgstash-n="shell::git::branch::stash -n"

# shell::git::branch::stash::remove::fzf
alias sgrmstshf="shell::git::branch::stash::remove::fzf"
alias sgrmstshf-n="shell::git::branch::stash::remove::fzf"
alias sgrmstsh="shell::git::branch::stash::remove::fzf"
alias sgrmstsh-n="shell::git::branch::stash::remove::fzf -n"
alias sgrmshf="shell::git::branch::stash::remove::fzf"
alias sgrmshf-n="shell::git::branch::stash::remove::fzf -n"

# shell::git::branch::stash::preview::fzf
alias sgstshpf="shell::git::branch::stash::preview::fzf"
alias sgstshpf-n="shell::git::branch::stash::preview::fzf -n"
alias sgstshp="shell::git::branch::stash::preview::fzf"
alias sgstshp-n="shell::git::branch::stash::preview::fzf -n"
alias sgstshpreview="shell::git::branch::stash::preview::fzf"
alias sgstshpreview-n="shell::git::branch::stash::preview::fzf -n"

# shell::git::manage::fzf
alias sgmanage="shell::git::manage::fzf"
alias sgmanage-n="shell::git::manage::fzf -n"

# shell::git::isolate
alias sgiso="shell::git::isolate"
alias sgiso-n="shell::git::isolate -n"
alias sgisof="shell::git::isolate"
alias sgisof-n="shell::git::isolate -n"

# shell::git::diff::fzf
alias sgdiff="shell::git::diff::fzf"
alias sgdiff-s="shell::git::diff::fzf --staged"
alias sgdiff-p="shell::git::diff::fzf --pick"
alias sgdiff-n="shell::git::diff::fzf -n"

# shell::git::patch::create
alias sgpatch="shell::git::patch::create"
alias sgpatch-n="shell::git::patch::create -n"

# shell::git::patch::apply::fzf
alias sgpatchaf="shell::git::patch::apply::fzf"
alias sgpatchaf-n="shell::git::patch::apply::fzf -n"

# shell::git::branch::stash::apply::fzf
alias sgstshaf="shell::git::branch::stash::apply::fzf"
alias sgstshaf-n="shell::git::branch::stash::apply::fzf -n"
alias sgstshapplyf="shell::git::branch::stash::apply::fzf"
alias sgstshapplyf-n="shell::git::branch::stash::apply::fzf -n"
alias sgstshapply="shell::git::branch::stash::apply::fzf"
alias sgstshapply-n="shell::git::branch::stash::apply::fzf -n"

# shell::git::commit::message::base
alias sgcmb="shell::git::commit::message::base"
alias sgcmb-n="shell::git::commit::message::base -n"

# shell::git::commit::spec
alias sgcs="shell::git::commit::spec"
alias sgcs-n="shell::git::commit::spec -n"

# shell::git::commit::spec::current
alias sgcsc="shell::git::commit::spec::current"
alias sgcsc-n="shell::git::commit::spec::current -n"
alias sgchc="shell::git::commit::spec::current"
alias sgchc-n="shell::git::commit::spec::current -n"
alias sgbcc="shell::git::commit::spec::current"
alias sgbcc-n="shell::git::commit::spec::current -n"
alias sgh="shell::git::commit::spec::current"
alias sgh-n="shell::git::commit::spec::current -n"
alias sgbh="shell::git::commit::spec::current"
alias sgbh-n="shell::git::commit::spec::current -n"
alias sglog="shell::git::commit::spec::current"
alias sglog-n="shell::git::commit::spec::current -n"

# shell::git::commit::all
alias sgca="shell::git::commit::all"
alias sgca-n="shell::git::commit::all -n"

# shell::git::commit::spec::fzf
alias sgcsf="shell::git::commit::spec::fzf"
alias sgcsf-n="shell::git::commit::spec::fzf -n"

# shell::git::commit::spec::search
alias sgcss="shell::git::commit::spec::search"
alias sgcss-n="shell::git::commit::spec::search -n"
alias sgcp="shell::git::commit::spec::search"
alias sgcp-n="shell::git::commit::spec::search -n"
alias sgcmp="shell::git::commit::spec::search"
alias sgcmp-n="shell::git::commit::spec::search -n"
alias sgcommitpick="shell::git::commit::spec::search"

# shell::git::commit::spec::search::current
alias sgcssc="shell::git::commit::spec::search::current"
alias sgcssc-n="shell::git::commit::spec::search::current -n"
alias sgcpick="shell::git::commit::spec::search::current"
alias sgcpick-n="shell::git::commit::spec::search::current -n"

# shell::git::commit::all::search
alias sgcas="shell::git::commit::all::search"
alias sgcas-n="shell::git::commit::all::search -n"

# shell::git::commit::pick::local
alias sgcpickl="shell::git::commit::pick::local"
alias sgcpickl-n="shell::git::commit::pick::local -n"

# shell::git::commit::pick::remote
alias sgcpickr="shell::git::commit::pick::remote"
alias sgcpickr-n="shell::git::commit::pick::remote -n"

# shell::git::commit::create
alias sgcc="shell::git::commit::create"
alias sgcc-n="shell::git::commit::create -n"
alias sgcf="shell::git::commit::create"
alias sgcf-n="shell::git::commit::create -n"

# shell::git::commit::predict
alias sgcpd="shell::git::commit::predict"
alias sgcpd-n="shell::git::commit::predict -n"
alias sgcpredict="shell::git::commit::predict"
alias sgcpredict-n="shell::git::commit::predict -n"
alias sgcfpredict="shell::git::commit::predict"
alias sgcfpredict-n="shell::git::commit::predict -n"
alias sgcfpd="shell::git::commit::predict"
alias sgcfpd-n="shell::git::commit::predict -n"

# shell::git::commit::checkout
alias sgco="shell::git::commit::checkout"
alias sgco-n="shell::git::commit::checkout -n"

# shell::git::commit::checkout::fzf
alias sgcof="shell::git::commit::checkout::fzf"
alias sgcof-n="shell::git::commit::checkout::fzf -n"

# shell::git::tag::create
alias sgtc="shell::git::tag::create"
alias sgtc-n="shell::git::tag::create -n"

# shell::git::tag::remove
alias sgrmt="shell::git::tag::remove"
alias sgrmt-n="shell::git::tag::remove -n"

# shell::git::tag::checkout
alias sgtco="shell::git::tag::checkout"
alias sgtco-n="shell::git::tag::checkout -n"

# shell::git::tag::checkout::fzf
alias sgtcof="shell::git::tag::checkout::fzf"
alias sgtcof-n="shell::git::tag::checkout::fzf -n"

# shell::git::tag::all
alias sgta="shell::git::tag::all"
alias sgta-n="shell::git::tag::all -n"

# shell::git::tag::remove::fzf
alias sgrmtf="shell::git::tag::remove::fzf"
alias sgrmtf-n="shell::git::tag::remove::fzf -n"

# shell::git::commit::revert::fzf
alias sgcrf="shell::git::commit::revert::fzf"
alias sgcrf-n="shell::git::commit::revert::fzf -n"
alias sgcrevertf="shell::git::commit::revert::fzf"
alias sgcrevertf-n="shell::git::commit::revert::fzf -n"
alias sgcrevert="shell::git::commit::revert::fzf"
alias sgcrevert-n="shell::git::commit::revert::fzf -n"

# shell::git::commit::spec::history::fzf
alias sgchf="shell::git::commit::spec::history::fzf"
alias sgchf-n="shell::git::commit::spec::history::fzf -n"
alias sgchistoryf="shell::git::commit::spec::history::fzf"
alias sgchistoryf-n="shell::git::commit::spec::history::fzf -n"
alias sgchistory="shell::git::commit::spec::history::fzf"
alias sgchistory-n="shell::git::commit::spec::history::fzf -n"

# shell::git::commit::spec::history::fzf::current
alias sgchfc="shell::git::commit::spec::history::fzf::current"
alias sgchfc-n="shell::git::commit::spec::history::fzf::current -n"
alias sgchistoryfc="shell::git::commit::spec::history::fzf::current"
alias sgchistoryfc-n="shell::git::commit::spec::history::fzf::current -n"
alias sgchistoryc="shell::git::commit::spec::history::fzf::current"
alias sgchistoryc-n="shell::git::commit::spec::history::fzf::current -n"

# ////////////////////
# Shell git basic aliases
# ///////////////////

# git add
alias sga="git add"
# git add all
alias sgaa="git add ."
# git status
alias sgs="git status"
alias sgst="sgs"
# git status -s
alias sgsst="git status -s"

# ////////////////////
# Shell kernel aliases
# ///////////////////

# clear
alias c="clear"

# ////////////////////
# Shell python aliases
# ///////////////////

# shell::python::install
alias spi="shell::python::install"
alias spi-n="shell::python::install -n"

# shell::python::is_installed
alias spii="shell::python::is_installed"
alias spii-n="shell::python::is_installed -n"

# shell::python::uninstall
alias spu="shell::python::uninstall"
alias spu-n="shell::python::uninstall -n"

# shell::python::pip::uninstall
alias spipu="shell::python::pip::uninstall"
alias spipu-n="shell::python::pip::uninstall -n"

# shell::python::pip::uninstall::all
alias spipua="shell::python::pip::uninstall::all"
alias spipua-n="shell::python::pip::uninstall::all -n"
alias sipuall="shell::python::pip::uninstall::all"
alias sipuall-n="shell::python::pip::uninstall::all -n"

# shell::python::venv::create
alias spvc="shell::python::venv::create"
alias spvc-n="shell::python::venv::create -n"

# shell::python::venv::pkg::install
alias spvpi="shell::python::venv::pkg::install"
alias spvpi-n="shell::python::venv::pkg::install -n"

# shell::python::venv::pkg::uninstall
alias spvpu="shell::python::venv::pkg::uninstall"
alias spvpu-n="shell::python::venv::pkg::uninstall -n"

# shell::python::venv::pkg::uninstall::fzf
alias spvpuf="shell::python::venv::pkg::uninstall::fzf"
alias spvpuf-n="shell::python::venv::pkg::uninstall::fzf -n"

# shell::python::venv::activate::fzf
alias spvaf="shell::python::venv::activate::fzf"
alias spvaf-n="shell::python::venv::activate::fzf -n"

# shell::python::venv::pkg::upgrade
alias spvpug="shell::python::venv::pkg::upgrade"
alias spvpug-n="shell::python::venv::pkg::upgrade -n"
alias spvupgrade="shell::python::venv::pkg::upgrade"
alias spvupgrade-n="shell::python::venv::pkg::upgrade -n"

# shell::python::venv::pkg::upgrade::fzf
alias spvpugf="shell::python::venv::pkg::upgrade::fzf"
alias spvpugf-n="shell::python::venv::pkg::upgrade::fzf -n"
alias spvupgradef="shell::python::venv::pkg::upgrade::fzf"
alias spvupgradef-n="shell::python::venv::pkg::upgrade::fzf -n"

# shell::python::venv::pkg::freeze
alias spvpfr="shell::python::venv::pkg::freeze"
alias spvpfr-n="shell::python::venv::pkg::freeze -n"
alias spvfreeze="shell::python::venv::pkg::freeze"
alias spvfreeze-n="shell::python::venv::pkg::freeze -n"

# shell::python::venv::pkg::install::requirements
alias spvpir="shell::python::venv::pkg::install::requirements"
alias spvpir-n="shell::python::venv::pkg::install::requirements -n"
alias spvinstallr="shell::python::venv::pkg::install::requirements"
alias spvinstallr-n="shell::python::venv::pkg::install::requirements -n"
alias spvinstallrequirements="shell::python::venv::pkg::install::requirements"
alias spvinstallrequirements-n="shell::python::venv::pkg::install::requirements -n"

# shell::python::gitignore::add
alias spgiga="shell::python::gitignore::add"
alias spgiga-n="shell::python::gitignore::add -n"
alias spgitignoreadd="shell::python::gitignore::add"
alias spgitignoreadd-n="shell::python::gitignore::add -n"

# ////////////////////
# Shell ask aliases
# ///////////////////

# shell::ask::reply
alias sar="shell::ask::reply"
alias sar-n="shell::ask::reply -n"
alias sarq="shell::ask::reply"
alias sarq-n="shell::ask::reply -n"
alias sarquestion="shell::ask::reply"
alias sarquestion-n="shell::ask::reply -n"

# shell::ask::deny
alias sad="shell::ask::deny"
alias sad-n="shell::ask::deny -n"

# shell::ask::accept
alias saa="shell::ask::accept"
alias saa-n="shell::ask::accept -n"

# shell::ask::text
alias sat="shell::ask::text"
alias sat-n="shell::ask::text -n"
alias satxt="shell::ask::text"
alias satxt-n="shell::ask::text -n"
alias sattext="shell::ask::text"
alias sattext-n="shell::ask::text -n"

# shell::ask::password
alias sap="shell::ask::password"
alias sap-n="shell::ask::password -n"
alias sapp="shell::ask::password"
alias sapp-n="shell::ask::password -n"
alias sappassword="shell::ask::password"
alias sappassword-n="shell::ask::password -n"

# shell::ask::number
alias san="shell::ask::number"
alias san-n="shell::ask::number -n"
alias sann="shell::ask::number"
alias sann-n="shell::ask::number -n"
alias sannumber="shell::ask::number"
alias sannumber-n="shell::ask::number -n"

# shell::ask::path
alias sapath="shell::ask::path"
alias sapath-n="shell::ask::path -n"

# ////////////////////
# Shell file aliases
# ///////////////////

# shell::file::mime
alias sfm="shell::file::mime"
alias sfm-n="shell::file::mime -n"
alias sfmime="shell::file::mime"
alias sfmime-n="shell::file::mime -n"

# //////////////////////
# Shell validate aliases
# /////////////////////

# shell::validate::hostname
alias svh="shell::validate::hostname"

# shell::validate::ip::address
alias svip="shell::validate::ip::address"
alias svipaddr="shell::validate::ip::address"

# ///////////////////////
# Shell directory aliases
# //////////////////////

# shell::directory::back
alias sdb="shell::directory::back"

# shell::directory::open
alias sdo="shell::directory::open"

# //////////////////////
# Shell encode aliases
# /////////////////////

# shell::encode::file::base64
alias sefb="shell::encode::file::base64"

# /////////////////////
# Shell link aliases
# ////////////////////

# shell::link::hard
alias slh="shell::link::hard"
alias slh-n="shell::link::hard -n"

# ///////////////////////
# Shell skill aliases
# //////////////////////

# shell::skill::install
alias ssk-in="shell::skill::install"
alias ssk-in-n="shell::skill::install -n"

# shell::skill::upgrade
alias ssk-up="shell::skill::upgrade"
alias ssk-up-n="shell::skill::upgrade -n"

# shell::skill::uninstall
alias ssk-rm="shell::skill::uninstall"
alias ssk-rm-n="shell::skill::uninstall -n"

# shell::skill::sync
alias ssk-sync="shell::skill::sync"
alias ssk-sync-n="shell::skill::sync -n"

# shell::skill::list / shell::skill::installed
alias ssk-ls="shell::skill::list"
alias ssk-lsi="shell::skill::installed"

# shell::skill::audit::* (Cloudflare security-audit skill)
alias ssk-au-in="shell::skill::audit::install"
alias ssk-au-in-n="shell::skill::audit::install -n"
alias ssk-au-up="shell::skill::audit::upgrade"
alias ssk-au-up-n="shell::skill::audit::upgrade -n"
alias ssk-au-rm="shell::skill::audit::uninstall"
alias ssk-au-rm-n="shell::skill::audit::uninstall -n"
alias ssk-au-st="shell::skill::audit::status"

# ///////////////////////////
# Shell logger style aliases
# //////////////////////////

# shell::logger::style::set::fzf
alias slgs="shell::logger::style::set::fzf"
alias slgs-n="shell::logger::style::set::fzf -n"

# shell::logger::style::get / list / reset
alias slgs-get="shell::logger::style::get"
alias slgs-ls="shell::logger::style::list"
alias slgs-reset="shell::logger::style::reset"

# ///////////////////
# Shell brew aliases
# //////////////////

# Control panel and fzf pickers (append -n for a dry run: choices are made, nothing is changed).
alias sbm="shell::brew::manage" # Homebrew control panel (fzf menu)
alias sbm-n="shell::brew::manage -n"
alias sbi="shell::brew::install::fzf" # browse formulae, install the ones you pick
alias sbi-n="shell::brew::install::fzf -n"
alias sbic="shell::brew::install::fzf --cask" # browse casks, install the ones you pick
alias sbic-n="shell::brew::install::fzf --cask -n"
alias sbrm="shell::brew::uninstall::fzf" # pick installed formulae and uninstall them
alias sbrm-n="shell::brew::uninstall::fzf -n"
alias sbrmc="shell::brew::uninstall::fzf --cask" # pick installed casks and uninstall them
alias sbrmc-n="shell::brew::uninstall::fzf --cask -n"
alias sbup="shell::brew::upgrade::fzf" # pick outdated packages and upgrade them
alias sbup-n="shell::brew::upgrade::fzf -n"
alias sbin="shell::brew::info::fzf" # browse installed packages with brew info
alias sbpin="shell::brew::pin::fzf" # pin packages
alias sbpin-n="shell::brew::pin::fzf -n"
alias sbunpin="shell::brew::unpin::fzf" # unpin packages
alias sbunpin-n="shell::brew::unpin::fzf -n"
alias sbsv="shell::brew::services::fzf" # start / stop / restart services
alias sbsv-n="shell::brew::services::fzf -n"
alias sbut="shell::brew::untap::fzf" # remove taps
alias sbut-n="shell::brew::untap::fzf -n"

# Unused packages and disk usage.
alias sbun="shell::brew::unused"       # report orphans and stale formulae (read-only)
alias sbunf="shell::brew::unused::fzf" # pick unused packages and remove them
alias sbunf-n="shell::brew::unused::fzf -n"
alias sbor="shell::brew::unused --orphans" # report dependencies nothing needs
alias sbtidy="shell::brew::tidy"           # preview, then autoremove + cleanup
alias sbtidy-n="shell::brew::tidy -n"
alias sbsz="shell::brew::size" # largest installed packages

# Plain commands.
alias sbl="shell::brew::list"
alias sbo="shell::brew::outdated"
alias sbu="shell::brew::update"
alias sbug="shell::brew::upgrade"
alias sbug-n="shell::brew::upgrade -n"
alias sbdr="shell::brew::doctor"
alias sbs="shell::brew::search"
alias sbbd="shell::brew::bundle::dump"
alias sbbi="shell::brew::bundle::install"

# ///////////////////
# Shell nvm aliases
# //////////////////

# Control panel and fzf pickers (append -n for a dry run: choices are made, nothing is changed).
alias snm="shell::nvm::manage" # nvm control panel (fzf menu)
alias snm-n="shell::nvm::manage -n"
alias snmu="shell::nvm::use::fzf"     # pick an installed Node and switch this shell to it
alias snmi="shell::nvm::install::fzf" # browse Node versions, install the ones you pick
alias snmi-n="shell::nvm::install::fzf -n"
alias snmil="shell::nvm::install::fzf --lts" # the same, LTS versions only
alias snmil-n="shell::nvm::install::fzf --lts -n"
alias snmrm="shell::nvm::uninstall::fzf" # pick installed Node versions and uninstall them
alias snmrm-n="shell::nvm::uninstall::fzf -n"
alias snmd="shell::nvm::default::fzf" # pick the default version
alias snmd-n="shell::nvm::default::fzf -n"
alias snma="shell::nvm::alias::fzf" # name an alias for a version
alias snma-n="shell::nvm::alias::fzf -n"
alias snmua="shell::nvm::unalias::fzf" # delete aliases
alias snmua-n="shell::nvm::unalias::fzf -n"
alias snmrc="shell::nvm::nvmrc::fzf" # pin this project's Node version (.nvmrc)
alias snmrc-n="shell::nvm::nvmrc::fzf -n"
alias snmmv="shell::nvm::migrate::fzf" # install a newer Node and carry the global packages over
alias snmmv-n="shell::nvm::migrate::fzf -n"
alias snmx="shell::nvm::exec::fzf" # run a command with a picked Node version

# Unused versions and disk usage.
alias snmun="shell::nvm::unused"       # report Node versions nothing refers to (read-only)
alias snmunf="shell::nvm::unused::fzf" # pick unused versions and remove them
alias snmunf-n="shell::nvm::unused::fzf -n"
alias snmsz="shell::nvm::size" # largest Node versions and the download cache

# Plain commands.
alias snmls="shell::nvm::ls"
alias snmlr="shell::nvm::ls::remote"
alias snmc="shell::nvm::current"
alias snmdr="shell::nvm::doctor"
alias snmon="shell::nvm::autouse::on" # switch Node automatically on cd (.nvmrc)
alias snmoff="shell::nvm::autouse::off"

# Shell nvim aliases
alias snvim="shell::nvim::manage" # Neovim control panel (fzf menu)
alias snvim-n="shell::nvim::manage -n"
alias snvf="shell::nvim::feature::fzf" # turn Neovim features on or off
alias snvf-s="shell::nvim::feature::status"

# ///////////////////
# Shell ssh aliases
# //////////////////

# shell::ssh::connect::fzf
alias ssc="shell::ssh::connect::fzf"
alias ssc-n="shell::ssh::connect::fzf -n"

# shell::ssh::agent::add::fzf
alias ssa="shell::ssh::agent::add::fzf"
alias ssa-n="shell::ssh::agent::add::fzf -n"

# shell::ssh::permission::fix
alias ssp="shell::ssh::permission::fix"
alias ssp-n="shell::ssh::permission::fix -n"

# ///////////////////
# Shell rsync aliases
# //////////////////

# shell::rsync::sync
alias srsy="shell::rsync::sync"
alias srsy-n="shell::rsync::sync -n"

# shell::rsync::mirror
alias srmi="shell::rsync::mirror"
alias srmi-n="shell::rsync::mirror -n"

# shell::rsync::move
alias srmv="shell::rsync::move"
alias srmv-n="shell::rsync::move -n"

# shell::rsync::resume
alias srrs="shell::rsync::resume"
alias srrs-n="shell::rsync::resume -n"

# shell::rsync::diff
alias srdf="shell::rsync::diff"

# ////////////////////
# zsh helpers (shell::zsh::*)
# ///////////////////

alias szi="shell::zsh::install"                    # wire the library into ~/.zshrc
alias szi-n="shell::zsh::install -n"               # same, dry run
alias szm="shell::zsh::manage::fzf"                # zsh menu
alias szh="shell::zsh::history::search::fzf"       # search the shell history
alias szk="shell::zsh::process::kill::fzf"         # pick and stop processes
alias szs="shell::zsh::ssh::host::pick::fzf"       # pick an ssh host
alias szg="shell::zsh::bookmark::goto::fzf"        # go to a bookmark
alias szw="shell::zsh::git::worktree::switch::fzf" # switch git worktree
alias szc="shell::zsh::cache::clear"               # clear the picker cache
