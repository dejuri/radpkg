#!/bin/bash
set -e

ACTION=${1:-build}
BUILD_DIR=$([ "$IS_M32" = "1" ] && echo "build32" || echo "build")
KERNEL=${GLIBC_KERNEL:-5.10}

if [ "$ACTION" = "build" ]; then
    if [ "$IS_M32" != "1" ]; then
        if [ "$RAD_VERSION" = "2.44" ]; then
            wget -q -O glibc-fhs.patch https://www.linuxfromscratch.org/patches/downloads/glibc/glibc-fhs-1.patch
            wget -q -O glibc-upstream_fixes.patch https://www.linuxfromscratch.org/patches/downloads/glibc/glibc-2.44-upstream_fixes-5.patch
            patch -Np1 -i ./glibc-fhs.patch
            patch -Np1 -i ./glibc-upstream_fixes.patch
        else
            wget -q -O glibc-fhs.patch https://www.linuxfromscratch.org/patches/lfs/12.4/glibc-2.42-fhs-1.patch
            patch -Np1 -i ./glibc-fhs.patch
            sed -e '/unistd.h/i #include <string.h>' \
                -e '/libc_rwlock_init/c __libc_rwlock_define_initialized (, reset_lock); memcpy (\&lock, \&reset_lock, sizeof (lock));' \
                -i stdlib/abort.c
        fi
        sed '/test-installation/s@$(PERL)@echo not running@' -i Makefile
        sed '/RTLDLIST=/s@/usr@@g' -i elf/ldd
    fi

    rm -rf "$BUILD_DIR"
    mkdir -p "$BUILD_DIR"
    cd "$BUILD_DIR"
    echo 'rootsbindir=/usr/sbin' > configparms

    if [ "$IS_M32" = "1" ]; then
        export CC="gcc -m32" CXX="g++ -m32"
        GCC_VER=$(gcc -dumpversion)
        export LIBRARY_PATH="/usr/lib/gcc/x86_64-pc-linux-gnu/${GCC_VER}/32:${LIBRARY_PATH:-}"

        ../configure \
            --prefix=$PREFIX \
            --host=i686-pc-linux-gnu \
            --build=$(../scripts/config.guess) \
            --libdir=$LIBDIR \
            --libexecdir=$LIBDIR \
            --disable-werror \
            --disable-nscd \
            libc_cv_slibdir=$LIBDIR \
            --enable-stack-protector=strong \
            --enable-kernel=$KERNEL
    else
        ../configure --prefix=$PREFIX \
            --disable-werror \
            --disable-nscd \
            libc_cv_slibdir=$LIBDIR \
            --enable-stack-protector=strong \
            --enable-kernel=$KERNEL
    fi
    make -j$RAD_CORES

elif [ "$ACTION" = "install" ]; then
    if [ "$IS_M32" = "1" ]; then
        STAGE=$PWD/m32-image
        rm -rf "$STAGE"
        make -C "$BUILD_DIR" DESTDIR="$STAGE" install
        mkdir -p $DESTDIR$LIBDIR $DESTDIR$PREFIX/include/gnu
        cp -a $STAGE$LIBDIR/. $DESTDIR$LIBDIR/
        install -vm644 $STAGE$PREFIX/include/gnu/lib-names-32.h \
                       $STAGE$PREFIX/include/gnu/stubs-32.h \
                       $DESTDIR$PREFIX/include/gnu/
        mkdir -p $DESTDIR/etc/ld.so.conf.d
        echo "$LIBDIR" > $DESTDIR/etc/ld.so.conf.d/lib32.conf
        rm -rf "$STAGE"
    else
        make -C "$BUILD_DIR" DESTDIR="$DESTDIR" install
    fi
fi
