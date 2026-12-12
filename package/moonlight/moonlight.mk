################################################################################
#
# moonlight - game streaming client (Moonlight / Sunshine protocol)
#
# Part of the BananaOS external tree: drop this directory in
# buildroot/package/moonlight and source its Config.in from buildroot/Config.in
# (buildroot/external.mk picks up package/*/*.mk automatically).
#
# Build notes:
#  - Upstream supports "no desktop environment" through qmake CONFIG flags only:
#      embedded  -> EMBEDDED_BUILD      (app/wm.cpp: no WM / DE assumptions)
#      gpuslow   -> GL_IS_SLOW          (cheap render path by default)
#      config_EGL-> HAVE_EGL            (EGL/GLES video renderer, needs EGL+GLES)
#  - Software H.264/HEVC decoding: upstream Linux builds only know VAAPI, VDPAU,
#    MMAL, CUDA and Vulkan. There is no V4L2/rkmpp path, so the RK3568's rkvdec
#    stays unused in this recipe (see the port README, risk R2).
#  - libdrm is selected so the DRM renderer (ffmpeg-renderers/drm.cpp) and the
#    DRM-master hooks are compiled in; they are what lets video take the display
#    from Qt's eglfs during a stream.
#
################################################################################

MOONLIGHT_VERSION = 6.2.0
MOONLIGHT_SITE = https://github.com/moonlight-stream/moonlight-qt/releases/download/v$(MOONLIGHT_VERSION)
MOONLIGHT_SOURCE = MoonlightSrc-$(MOONLIGHT_VERSION).tar.gz
MOONLIGHT_LICENSE = GPL-3.0+
MOONLIGHT_LICENSE_FILES = LICENSE

MOONLIGHT_DEPENDENCIES = \
	host-pkgconf \
	qt5base \
	qt5declarative \
	qt5quickcontrols2 \
	qt5svg \
	qt5graphicaleffects \
	sdl2 \
	sdl2_ttf \
	ffmpeg \
	openssl \
	opus \
	libdrm

MOONLIGHT_QMAKE_OPTS = \
	CONFIG+=release \
	CONFIG+=disable-prebuilts \
	CONFIG+=embedded \
	CONFIG+=gpuslow \
	CONFIG+=config_EGL \
	PREFIX=/usr

# The QML UI is compiled into the binary (app/qml.qrc), but the QML modules it
# imports (QtQuick, QtQuick.Controls 2, QtGraphicalEffects, QtSvg) have to be
# present in the target rootfs at runtime. qt5declarative/qt5quickcontrols2/
# qt5svg/qt5graphicaleffects below provide them.

define MOONLIGHT_CONFIGURE_CMDS
	(cd $(@D) && $(TARGET_MAKE_ENV) $(HOST_DIR)/bin/qmake $(MOONLIGHT_QMAKE_OPTS))
endef

# Upstream's root .pro is a SUBDIRS project with debug_and_release; the release
# target is what their own build scripts run (scripts/build-appimage.sh).
define MOONLIGHT_BUILD_CMDS
	$(TARGET_MAKE_ENV) $(MAKE) -C $(@D) release
endef

# Use upstream's install rules instead of copying a guessed binary path: with
# debug_and_release + SUBDIRS the output can end up in app/release/, and the
# rules also place the .desktop, icon and appdata files.
define MOONLIGHT_INSTALL_TARGET_CMDS
	$(TARGET_MAKE_ENV) $(MAKE) -C $(@D) install INSTALL_ROOT=$(TARGET_DIR)
	$(INSTALL) -D -m 0755 $(MOONLIGHT_PKGDIR)/moonlight-run.sh \
		$(TARGET_DIR)/usr/bin/moonlight-run
endef

$(eval $(generic-package))
