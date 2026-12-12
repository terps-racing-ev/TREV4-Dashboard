################################################################################
#
# trev-dash
#
################################################################################

TREV_DASH_VERSION = 0.1.0
TREV_DASH_SITE = $(BR2_EXTERNAL_TREV_PATH)/..
TREV_DASH_SITE_METHOD = local
TREV_DASH_LICENSE = MIT
TREV_DASH_LICENSE_FILES = LICENSE
TREV_DASH_DEPENDENCIES = host-pkgconf fontconfig

# Copy only what the build needs. target/ alone can be gigabytes.
TREV_DASH_OVERRIDE_SRCDIR_RSYNC_EXCLUSIONS = \
	--exclude=/target --exclude=/os --exclude=/tools --exclude=/docs \
	--exclude=/.vscode

# Buildroot vendors crates only for downloaded packages. This package is
# copied from the checkout instead, so vendor its crates after the copy.
# This replaces the checkout's .cargo/config.toml, which only has settings
# for Windows targets.
define TREV_DASH_CARGO_VENDOR
	mkdir -p $(BR_CARGO_HOME) $(@D)/.cargo
	cd $(@D) && $(HOST_MAKE_ENV) CARGO_HOME=$(BR_CARGO_HOME) \
		flock $(BR_CARGO_HOME)/.br-lock \
		cargo vendor --locked VENDOR > $(@D)/.cargo/config.toml
endef
TREV_DASH_POST_RSYNC_HOOKS += TREV_DASH_CARGO_VENDOR

# Buildroot exports CC, CFLAGS and so on for the target. Build scripts and
# build dependencies (the Slint compiler) run on the build machine, so give the
# cc crate the host tools for the host triple.
TREV_DASH_HOST_TRIPLE = $(subst -,_,$(RUSTC_HOST_NAME))

# Buildroot's Cargo defaults override Cargo.toml's release profile. Restore
# it (opt-level 3, fat LTO, one codegen unit), and tune for the board's CPU.
TREV_DASH_CARGO_ENV = \
	PKG_CONFIG_ALLOW_CROSS=1 \
	CC_$(TREV_DASH_HOST_TRIPLE)="$(HOSTCC)" \
	CXX_$(TREV_DASH_HOST_TRIPLE)="$(HOSTCXX)" \
	AR_$(TREV_DASH_HOST_TRIPLE)="$(HOSTAR)" \
	CFLAGS_$(TREV_DASH_HOST_TRIPLE)="$(HOST_CFLAGS)" \
	CXXFLAGS_$(TREV_DASH_HOST_TRIPLE)="$(HOST_CXXFLAGS)" \
	CARGO_PROFILE_RELEASE_OPT_LEVEL=3 \
	CARGO_PROFILE_RELEASE_LTO=true \
	CARGO_PROFILE_RELEASE_CODEGEN_UNITS=1 \
	CARGO_TARGET_$(call UPPERCASE,$(RUSTC_TARGET_NAME))_RUSTFLAGS="$(if $(BR2_GCC_TARGET_CPU),-C target-cpu=$(call qstrip,$(BR2_GCC_TARGET_CPU)))"

TREV_DASH_CARGO_BUILD_OPTS = --bin dash

TREV_DASH_PROFILE_DIR = $(@D)/target/$(RUSTC_TARGET_NAME)/$(if $(BR2_ENABLE_DEBUG),debug,release)

# "dash" is also the name of a shell, so install the binary as trev-dash.
define TREV_DASH_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(TREV_DASH_PROFILE_DIR)/dash \
		$(TARGET_DIR)/usr/bin/trev-dash
	rm -rf $(TARGET_DIR)/usr/share/trev-dash/config
	mkdir -p $(TARGET_DIR)/usr/share/trev-dash
	cp -r $(@D)/config $(TARGET_DIR)/usr/share/trev-dash/config
endef

$(eval $(cargo-package))
