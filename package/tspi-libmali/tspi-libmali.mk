################################################################################
#
# tspi-libmali
#
################################################################################

# Individual files; the mirrors repository holds ~10 GB of blobs.
TSPI_LIBMALI_VERSION = 34f626298b0e8f884545365b66bb47678266e8d7
TSPI_LIBMALI_RAW = https://raw.githubusercontent.com/JeffyCN/mirrors/$(TSPI_LIBMALI_VERSION)
TSPI_LIBMALI_LIB = libmali-bifrost-g52-g24p0-gbm.so
TSPI_LIBMALI_SITE = $(TSPI_LIBMALI_RAW)/lib/aarch64-linux-gnu
TSPI_LIBMALI_SOURCE = $(TSPI_LIBMALI_LIB)
# GLES 1 headers are left out: include/GLES/egl.h would clash with EGL/egl.h
# in the download directory, and nothing here uses OpenGL ES 1.
TSPI_LIBMALI_HEADERS = \
	EGL/egl.h EGL/eglext.h EGL/eglext_angle.h EGL/eglmesaext.h \
	EGL/eglplatform.h \
	GLES2/gl2.h GLES2/gl2ext.h GLES2/gl2platform.h \
	GLES3/gl3.h GLES3/gl31.h GLES3/gl32.h GLES3/gl3ext.h GLES3/gl3platform.h \
	KHR/mali_khrplatform.h
TSPI_LIBMALI_EXTRA_DOWNLOADS = \
	$(addprefix $(TSPI_LIBMALI_RAW)/include/,$(TSPI_LIBMALI_HEADERS)) \
	$(TSPI_LIBMALI_RAW)/include/GBM/21.1.0/gbm.h \
	$(TSPI_LIBMALI_RAW)/END_USER_LICENCE_AGREEMENT.txt
TSPI_LIBMALI_LICENSE = Proprietary
TSPI_LIBMALI_LICENSE_FILES = END_USER_LICENCE_AGREEMENT.txt
TSPI_LIBMALI_INSTALL_STAGING = YES
TSPI_LIBMALI_DEPENDENCIES = libdrm
TSPI_LIBMALI_PROVIDES = libegl libgles libgbm

# Development names; the library's SONAME is libmali.so.1.
TSPI_LIBMALI_LINKS = libmali.so.1 libmali.so libEGL.so.1 libEGL.so \
	libGLESv2.so.2 libGLESv2.so libgbm.so.1 libgbm.so

define TSPI_LIBMALI_EXTRACT_CMDS
	cp $(TSPI_LIBMALI_DL_DIR)/$(TSPI_LIBMALI_LIB) \
		$(TSPI_LIBMALI_DL_DIR)/END_USER_LICENCE_AGREEMENT.txt $(@D)/
	$(foreach h,$(TSPI_LIBMALI_HEADERS) gbm.h, \
		$(INSTALL) -D -m 0644 $(TSPI_LIBMALI_DL_DIR)/$(notdir $(h)) \
			$(@D)/include/$(h)$(sep))
endef

# name, description, version, library
define TSPI_LIBMALI_PC
	printf 'prefix=/usr\nlibdir=$${prefix}/lib\nincludedir=$${prefix}/include\n\nName: %s\nDescription: %s\nVersion: %s\nLibs: -L$${libdir} -l%s\nCflags: -I$${includedir}\n' \
		$(1) "$(2)" $(3) $(4) > $(STAGING_DIR)/usr/lib/pkgconfig/$(1).pc
endef

define TSPI_LIBMALI_INSTALL_LIB
	$(INSTALL) -D -m 0755 $(@D)/$(TSPI_LIBMALI_LIB) $(1)/usr/lib/$(TSPI_LIBMALI_LIB)
	$(foreach l,$(TSPI_LIBMALI_LINKS),ln -sf $(TSPI_LIBMALI_LIB) $(1)/usr/lib/$(l)$(sep))
endef

define TSPI_LIBMALI_INSTALL_STAGING_CMDS
	$(call TSPI_LIBMALI_INSTALL_LIB,$(STAGING_DIR))
	cp -dpfr $(@D)/include/* $(STAGING_DIR)/usr/include/
	ln -sf mali_khrplatform.h $(STAGING_DIR)/usr/include/KHR/khrplatform.h
	mkdir -p $(STAGING_DIR)/usr/lib/pkgconfig
	$(call TSPI_LIBMALI_PC,egl,Mali EGL,1.5,EGL)
	$(call TSPI_LIBMALI_PC,glesv2,Mali OpenGL ES 2/3,3.2,GLESv2)
	$(call TSPI_LIBMALI_PC,gbm,Mali GBM,21.1.0,gbm)
endef

define TSPI_LIBMALI_INSTALL_TARGET_CMDS
	$(call TSPI_LIBMALI_INSTALL_LIB,$(TARGET_DIR))
endef

$(eval $(generic-package))
