.PHONY: help default host-keys host-keys-install discover-hw hypervisor-bootstrap hypervisor-install hypervisor-disarm hypervisor-access hypervisor-orphans pve-nag deps deps-force build check install-dev install-user rebuild apply list \
        publish clean-deps clean-project deep-clean all bootstrap-auth core-auth \
        update-watch update-watch-now update-watch-show update-watch-dry-run update-watch-ack update-watch-triage \
        health-watch health-watch-now health-watch-dry-run \
        patch-mcp patch-mcp-test patch-mcp-test-refresh patch-mcp-register slack-agent

# ---------- Config ----------
COLLECTION_NAME ?= deevnet-builder
REQS           ?= collections/requirements.yml
DEPS_STAMP     ?= .deps.stamp

# User-level collections (shared across repos)
USER_COLLECTIONS_PATH    ?= $(HOME)/.ansible/collections

# Project-local collections (this repo only)
PROJECT_COLLECTIONS_PATH ?= ./.ansible/collections

default: help

help:
	@printf "%s\n" \
"Targets:" \
"" \
"  host-keys LIMIT=<host|group>" \
"      Scan the hosts' SSH keys into the inventory's known_hosts record, for a pull request" \
"" \
"  host-keys-install" \
"      Install the inventory's known_hosts record on the builders (/etc/ssh/ssh_known_hosts)" \
"" \
"  deps" \
"      Install Galaxy dependency collections at the user level (~/.ansible/collections)" \
"      Only runs when collections/requirements.yml changes" \
"" \
"  deps-force" \
"      Force reinstall Galaxy dependency collections at the user level" \
"" \
"  build" \
"      Build the local collection into a versioned .tar.gz artifact" \
"" \
"  check" \
"      Syntax-check every playbook, with no inventory or vault (CI runs this)" \
"" \
"  install-dev" \
"      Build and install the collection into ./.ansible/collections (this repo only)" \
"" \
"  install-user" \
"      Build and install the collection into ~/.ansible/collections (for other repos)" \
"" \
"  publish" \
"      deps + build + install-user (user-level publish, not system-wide)" \
"" \
"  rebuild" \
"      deps + install-dev" \
"" \
"  apply" \
"      install-dev + run playbooks/site.yml using local collections first" \
"" \
"  list" \
"      Show installed collections in project and user paths" \
"" \
"  clean-deps" \
"      Remove dependency stamp (forces deps next time)" \
"" \
"  clean-project" \
"      Remove project-local collection install" \
"" \
"  deep-clean" \
"      Remove project + user collections and deps stamp" \
"" \
"  bootstrap-auth" \
"      Enable bootstrap-authoritative mode (DNS/DHCP/gateway for substrate)" \
"" \
"  core-auth" \
"      Transition to core router-authoritative mode (TFTP only on bootstrap)" \
"" \
"  discover-hw LIMIT=<host> [OFF=1]" \
"      Read a node's NICs, disks and BIOS from the PXE discovery boot (writes no disk)" \
"" \
"  hypervisor-install NODE=<host> CONFIRM=<host> [POWEROFF=1]" \
"      Install Proxmox hands-free over PXE (ERASES the OS disk), then bootstrap it" \
"  hypervisor-disarm NODE=<host>" \
"      Put a node's PXE entry back to booting its disk (after an interrupted install)" \
"  hypervisor-bootstrap LIMIT=<host> [ALLOW_CREATE=1]" \
"  hypervisor-access LIMIT=<host> [ISSUE_TOKENS=1]" \
"      Proxmox roles, users, tokens, ACLs; ISSUE_TOKENS=1 issues the automation token into the host vault" \
"  hypervisor-orphans LIMIT=<host> [REMOVE=1 CONFIRM=<host>]" \
"      Report guest volumes no guest owns (as after a reinstall); REMOVE=1 frees them" \
"      Proxmox roles, users, tokens, ACLs; ISSUE_TOKENS=1 issues the automation token into the host vault" \
"      First contact with a freshly installed hypervisor, as root (repos, packages, WoL; then the baseline)" \
"" \
"  pve-nag" \
"      Turn off the Proxmox web UI subscription popup on every hypervisor" \
"" \
"  update-watch" \
"      Deploy the update watcher on the Builder and its read-only check on the Builder VMs and hypervisors" \
"      (deevnet.mgmt's site.yml --tags update_check puts the check on the service VMs)" \
"" \
"  update-watch-now" \
"      Run the update watcher once now, writing its report in /srv/updates, and show its log" \
"" \
"  update-watch-dry-run" \
"      Print the notice and report the update watcher would write, without writing anything" \
"" \
"  update-watch-show" \
"      Show the scoreboard of updates waiting now, from the last run, whether or not anything is new" \
"" \
"  update-watch-ack" \
"      Acknowledge what is new: the login banner keeps the scoreboard, marked nothing new" \
"" \
"  update-watch-triage ITEM=... VERSION=... OUTCOME=... [NOTE=...]" \
"      Record how an upstream finding was triaged (v3); with no ITEM, list what is left" \
"" \
"  health-watch" \
"      Deploy the health watcher on the Builder and its read-only check on the Builder VMs and hypervisors" \
"      (deevnet.mgmt's site.yml --tags update_check puts the check on the service VMs)" \
"" \
"  health-watch-now" \
"      Run the health watcher once now, writing /srv/health/latest.txt, and show it" \
"" \
"  health-watch-dry-run" \
"      Print what the health watcher finds, without changing its state or the banner" \
"" \
"  slack-agent" \
"      Deploy the Slack Agent and the session broker on the Builder from a staged release (at the terminal: reads the vault)" \
"" \
"  patch-mcp" \
"      Deploy deevnet-patch-mcp on the Builder: patch tools for Claude over MCP (stdio), its polkit rule," \
"      and register it with the skills in every operator's Claude Code" \
"" \
"  patch-mcp-test" \
"      Start the patch MCP server, call every read-only tool, and report each result" \
"" \
"  patch-mcp-test-refresh" \
"      The same, then a fresh scan through its refresh_updates tool (about half a minute)" \
"" \
"  patch-mcp-register" \
"      Re-register the patch MCP server for you, and link the skills to this checkout (to follow its branch)"

# ---------- Deps ----------
$(DEPS_STAMP): $(REQS)
	ansible-galaxy collection install -r "$(REQS)" -p "$(USER_COLLECTIONS_PATH)"
	touch "$(DEPS_STAMP)"

deps: $(DEPS_STAMP)

deps-force:
	ansible-galaxy collection install -r "$(REQS)" --force -p "$(USER_COLLECTIONS_PATH)"
	touch "$(DEPS_STAMP)"

# ---------- Build ----------
build:
	ansible-galaxy collection build --force

# ---------- Check ----------
# Every playbook, parsed against localhost alone: no inventory, no vault.
check:
	@set -e; for p in $$(find playbooks -name '*.yml' | sort); do \
	  echo "syntax-check $$p"; \
	  ANSIBLE_HOST_PATTERN_MISMATCH=ignore ANSIBLE_LOCALHOST_WARNING=false \
	    ansible-playbook -i localhost, --syntax-check "$$p" >/dev/null; \
	done

# ---------- Install lanes ----------
install-dev: build
	@mkdir -p "$(PROJECT_COLLECTIONS_PATH)"
	@tarball="$$(ls -1t "$(COLLECTION_NAME)"-*.tar.gz 2>/dev/null | head -1)"; \
	test -n "$$tarball"; \
	echo "Installing tarball (dev): $$tarball"; \
	ansible-galaxy collection install "$$tarball" --force -p "$(PROJECT_COLLECTIONS_PATH)"

install-user: build
	@mkdir -p "$(USER_COLLECTIONS_PATH)"
	@tarball="$$(ls -1t "$(COLLECTION_NAME)"-*.tar.gz 2>/dev/null | head -1)"; \
	test -n "$$tarball"; \
	echo "Installing tarball (user): $$tarball"; \
	ansible-galaxy collection install "$$tarball" --force -p "$(USER_COLLECTIONS_PATH)"

# ---------- Workflows ----------
rebuild: deps install-dev

publish: deps install-user
	@echo "Published $(COLLECTION_NAME) to $(USER_COLLECTIONS_PATH)"

apply: install-dev
	@ANSIBLE_COLLECTIONS_PATH="$(PROJECT_COLLECTIONS_PATH):$(USER_COLLECTIONS_PATH)" \
	  ansible-playbook playbooks/site.yml

# The site's SSH host keys (CHG-0099): scan LIMIT's keys into the inventory's
# record for a pull request; host-keys-install puts the record on the builders.
host-keys: install-dev
	@test -n "$(LIMIT)" || { echo "usage: make host-keys LIMIT=<host|group>" >&2; exit 2; }
	@ANSIBLE_COLLECTIONS_PATH="$(PROJECT_COLLECTIONS_PATH):$(USER_COLLECTIONS_PATH)" \
	  ansible-playbook playbooks/host-keys.yml --limit '$(LIMIT)'

host-keys-install: install-dev
	@ANSIBLE_COLLECTIONS_PATH="$(PROJECT_COLLECTIONS_PATH):$(USER_COLLECTIONS_PATH)" \
	  ansible-playbook playbooks/site.yml --limit builder --tags host_keys

# ---------- Inspection ----------
list:
	@echo "== Project collections ($(PROJECT_COLLECTIONS_PATH)) =="
	@ANSIBLE_COLLECTIONS_PATH="$(PROJECT_COLLECTIONS_PATH)" ansible-galaxy collection list || true
	@echo
	@echo "== User collections ($(USER_COLLECTIONS_PATH)) =="
	@ANSIBLE_COLLECTIONS_PATH="$(USER_COLLECTIONS_PATH)" ansible-galaxy collection list || true

# ---------- Cleanup ----------
clean-deps:
	rm -f "$(DEPS_STAMP)"

clean-project:
	rm -rf "$(PROJECT_COLLECTIONS_PATH)"

deep-clean: clean-project
	rm -rf "$(USER_COLLECTIONS_PATH)"
	rm -f "$(DEPS_STAMP)"

all: rebuild apply

# ---------- Authority Mode Transitions ----------
bootstrap-auth: install-dev
	@ANSIBLE_COLLECTIONS_PATH="$(PROJECT_COLLECTIONS_PATH):$(USER_COLLECTIONS_PATH)" \
	  ansible-playbook playbooks/bootstrap-authoritative.yml

core-auth: install-dev
	@ANSIBLE_COLLECTIONS_PATH="$(PROJECT_COLLECTIONS_PATH):$(USER_COLLECTIONS_PATH)" \
	  ansible-playbook playbooks/core-authoritative.yml

# ---------- Hardware discovery ----------
# Read a node's NICs, disks and BIOS while it sits in the discovery boot
# (kickstart/discovery.ks: the Fedora installer held in %pre, no disk written).
# OFF=1 powers it off after. Report in ~/discovery/<host>.yml, outside git.
discover-hw: install-dev
	@test -n "$(LIMIT)" || { echo "usage: make discover-hw LIMIT=<host> [OFF=1]" >&2; exit 2; }
	@ANSIBLE_COLLECTIONS_PATH="$(PROJECT_COLLECTIONS_PATH):$(USER_COLLECTIONS_PATH)" \
	  ansible-playbook playbooks/discover-hardware.yml --limit '$(LIMIT)' \
	  $(if $(OFF),-e discovery_poweroff=true,)

# ---------- Proxmox ----------
# First contact with a freshly installed hypervisor, as root: repos, packages,
# Wake-on-LAN, UEFI boot order, root password, the automation account, then
# the data disk's storage. ALLOW_CREATE=1 creates its volume group (blank disk).
hypervisor-bootstrap: install-dev
	@test -n "$(LIMIT)" || { echo "usage: make hypervisor-bootstrap LIMIT=<host>" >&2; exit 2; }
	@ANSIBLE_COLLECTIONS_PATH="$(PROJECT_COLLECTIONS_PATH):$(USER_COLLECTIONS_PATH)" \
	  ansible-playbook playbooks/hypervisor-bootstrap.yml --limit '$(LIMIT)' \
	  $(if $(ALLOW_CREATE),-e proxmox_node_storage_allow_create=true,)

# Install Proxmox on a hypervisor hands-free over PXE. ERASES ITS OS DISK.
# Builds the node's installer in deevnet-image-factory (NO_BUILD=1 skips),
# arms its PXE entry, wakes it, disarms once the installer has loaded, waits
# for the installed node, then runs hypervisor-bootstrap (NO_BOOTSTRAP=1
# skips). POWEROFF=1 shuts a running node down first.
FACTORY_DIR ?= $(abspath ../deevnet-image-factory)
hypervisor-install: install-dev
	@test -n "$(NODE)" || { echo "usage: make hypervisor-install NODE=<host> CONFIRM=<host> [POWEROFF=1] [NO_BUILD=1] [NO_BOOTSTRAP=1]" >&2; exit 2; }
	@test "$(CONFIRM)" = "$(NODE)" || { echo "This erases $(NODE)'s OS disk. Re-run with CONFIRM=$(NODE)" >&2; exit 2; }
	$(if $(NO_BUILD),,$(MAKE) -C '$(FACTORY_DIR)' proxmox-pve-node NODE='$(NODE)')
	@ANSIBLE_COLLECTIONS_PATH="$(PROJECT_COLLECTIONS_PATH):$(USER_COLLECTIONS_PATH)" \
	  ansible-playbook playbooks/hypervisor-install.yml --limit '$(NODE)' \
	  -e hypervisor_install_confirm='$(CONFIRM)' \
	  -e hypervisor_install_src='$(FACTORY_DIR)/packer/proxmox/pve-iso/nodes/$(NODE)' \
	  $(if $(POWEROFF),-e hypervisor_install_poweroff=true,)
	$(if $(NO_BOOTSTRAP),,@ANSIBLE_COLLECTIONS_PATH="$(PROJECT_COLLECTIONS_PATH):$(USER_COLLECTIONS_PATH)" \
	  ansible-playbook playbooks/hypervisor-bootstrap.yml --limit '$(NODE)')

# Put a node's PXE entry back to booting its disk: for a hypervisor-install
# run that was interrupted while the node was armed.
hypervisor-disarm: install-dev
	@test -n "$(NODE)" || { echo "usage: make hypervisor-disarm NODE=<host>" >&2; exit 2; }
	@ANSIBLE_COLLECTIONS_PATH="$(PROJECT_COLLECTIONS_PATH):$(USER_COLLECTIONS_PATH)" \
	  ansible-playbook playbooks/hypervisor-install.yml --limit '$(NODE)' \
	  -e hypervisor_install_disarm_only=true

# A hypervisor's Proxmox roles, users, tokens and ACLs (site.yml, tag
# proxmox-access). ISSUE_TOKENS=1 issues its missing automation token into its
# host vault file (absent or decrypted); then `make vault` in the inventory.
hypervisor-access: install-dev
	@test -n "$(LIMIT)" || { echo "usage: make hypervisor-access LIMIT=<host> [ISSUE_TOKENS=1]" >&2; exit 2; }
	@ANSIBLE_COLLECTIONS_PATH="$(PROJECT_COLLECTIONS_PATH):$(USER_COLLECTIONS_PATH)" \
	  ansible-playbook playbooks/site.yml --limit '$(LIMIT)' --tags proxmox-access \
	  $(if $(ISSUE_TOKENS),-e proxmox_node_access_issue_tokens=true,)

# A hypervisor's orphaned guest volumes (no guest has their VMID), as after an
# OS reinstall. Reports only; REMOVE=1 CONFIRM=<host> frees them.
hypervisor-orphans: install-dev
	@test -n "$(LIMIT)" || { echo "usage: make hypervisor-orphans LIMIT=<host> [REMOVE=1 CONFIRM=<host>]" >&2; exit 2; }
	@ANSIBLE_COLLECTIONS_PATH="$(PROJECT_COLLECTIONS_PATH):$(USER_COLLECTIONS_PATH)" \
	  ansible-playbook playbooks/hypervisor-orphans.yml --limit '$(LIMIT)' \
	  $(if $(REMOVE),-e hypervisor_orphans_remove=true -e hypervisor_orphans_confirm='$(CONFIRM)',)

pve-nag: install-dev
	@ANSIBLE_COLLECTIONS_PATH="$(PROJECT_COLLECTIONS_PATH):$(USER_COLLECTIONS_PATH)" \
	  ansible-playbook playbooks/site.yml --limit hypervisors --tags nag

# ---------- Update watcher (Patch Management v2, v3) ----------
update-watch: install-dev
	@ANSIBLE_COLLECTIONS_PATH="$(PROJECT_COLLECTIONS_PATH):$(USER_COLLECTIONS_PATH)" \
	  ansible-playbook playbooks/site.yml --limit 'update_watchers:builder:hypervisors' --tags update_watch,update_check

# These run the watcher on this host, which is the Builder.
update-watch-now:
	sudo systemctl start deevnet-update-watch.service
	sudo journalctl -u deevnet-update-watch.service -n 20 --no-pager

update-watch-dry-run:
	sudo -u deevnet-watch /usr/local/sbin/deevnet-update-watch --config /etc/deevnet/update-watch.json --dry-run

# The scoreboard leads latest.txt on every run; the banner shows it only while
# there is news. This shows it any time, with when it was checked.
update-watch-show:
	@sed -n '1,/^Total/p' /srv/updates/latest.txt
	@grep '^Checked' /srv/updates/latest.txt

update-watch-ack:
	sudo -u deevnet-watch /usr/local/sbin/deevnet-update-watch --config /etc/deevnet/update-watch.json --ack

# Patch Management v3: record how one upstream finding was triaged, so it is not
# triaged twice. Without ITEM and VERSION it lists what is left to triage.
#   make update-watch-triage ITEM='OpenBao' VERSION=2.6.6 OUTCOME=patch NOTE='next cycle'
# OUTCOME: patch, new-line, end-of-life, archived, advisory or nothing.
update-watch-triage:
	@sudo -u deevnet-watch /usr/local/sbin/deevnet-update-watch --config /etc/deevnet/update-watch.json \
	  --triage "$(ITEM)" "$(VERSION)" "$(OUTCOME)" --note "$(NOTE)"

# ---------- Health watcher (INC-0007) ----------
# update_watch too: the health watcher uses its account.
health-watch: install-dev
	@ANSIBLE_COLLECTIONS_PATH="$(PROJECT_COLLECTIONS_PATH):$(USER_COLLECTIONS_PATH)" \
	  ansible-playbook playbooks/site.yml --limit 'update_watchers:builder:hypervisors' --tags update_watch,health_watch,update_check

health-watch-now:
	sudo systemctl start deevnet-health-watch.service
	cat /srv/health/latest.txt

health-watch-dry-run:
	sudo -u deevnet-watch /usr/local/sbin/deevnet-health-watch --config /etc/deevnet/health-watch.json --dry-run

# ---------- The Slack Agent and the session broker ----------
# Run at the terminal: it reads the vault. Stage the release first
# (make -C ../deevnet-slack-agent stage VERSION=...).
slack-agent: install-dev
	@ANSIBLE_COLLECTIONS_PATH="$(PROJECT_COLLECTIONS_PATH):$(USER_COLLECTIONS_PATH)" \
	  ansible-playbook playbooks/site.yml --limit slack_agents --tags slack_agent

# ---------- Patch tools for Claude (MCP) ----------
patch-mcp: install-dev
	@ANSIBLE_COLLECTIONS_PATH="$(PROJECT_COLLECTIONS_PATH):$(USER_COLLECTIONS_PATH)" \
	  ansible-playbook playbooks/site.yml --limit update_watchers --tags patch_mcp

patch-mcp-test:
	/usr/local/bin/deevnet-patch-mcp --self-test

# The same, then a fresh scan through refresh_updates (about half a minute).
patch-mcp-test-refresh:
	/usr/local/bin/deevnet-patch-mcp --self-test --refresh

# make patch-mcp already registers the server and links the installed skills for
# every operator. This is for skill development: it links the skills to this
# checkout instead, so they follow its branch. User scope: /srv/dvnt, where Claude
# runs, is the organization's .github checkout.
patch-mcp-register:
	-claude mcp remove deevnet-patch --scope user >/dev/null 2>&1
	claude mcp add --scope user deevnet-patch -- /usr/local/bin/deevnet-patch-mcp
	mkdir -p $(HOME)/.claude/skills
	@for d in skills/*/; do n=$$(basename $$d); ln -sfn "$(CURDIR)/skills/$$n" "$(HOME)/.claude/skills/$$n"; echo "skill $$n linked"; done
