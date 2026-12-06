#!/bin/sh
# shellcheck shell=bash disable=SC2012,SC2016,SC2317,SC2329

# SHA-1 of the text: macOS has shasum, not sha1sum.
sha1() {
  if command -v sha1sum >/dev/null 2>&1; then printf %s "$1" | sha1sum | cut -c1-40
  else printf %s "$1" | shasum | cut -c1-40
  fi
}

setup() {
  create_test_root
  STORE="$TEST_HOME/images"
  printf 'GIF89a picture' > "$TEST_HOME/a.gif"
  A_NAME="$(sha1 'GIF89a picture').gif"
}

cleanup() {
  cleanup_test_root
}

store_image() {
  sh "$SHELLSPEC_PROJECT_ROOT/herdr/mods/files-plus/store-image.sh" "$@"
}

store_files() {
  ls -A "$STORE" 2>/dev/null | tr '\n' ' '
}

Describe 'files-plus store-image.sh'
  Before 'setup'
  After 'cleanup'

  It 'copies the image under its content hash and prints the name'
    When run store_image "$TEST_HOME/a.gif" "$STORE" gif
    The status should be success
    The output should equal "$A_NAME"
    The contents of file "$STORE/$A_NAME" should equal 'GIF89a picture'
  End

  It 'keeps one copy of an unchanged image'
    store_image "$TEST_HOME/a.gif" "$STORE" gif > /dev/null
    When run store_image "$TEST_HOME/a.gif" "$STORE" gif
    The output should equal "$A_NAME"
    The result of function store_files should equal "$A_NAME "
  End

  It 'gives a changed image a new name'
    store_image "$TEST_HOME/a.gif" "$STORE" gif > /dev/null
    printf 'GIF89a changed' > "$TEST_HOME/a.gif"
    When run store_image "$TEST_HOME/a.gif" "$STORE" gif
    The output should not equal "$A_NAME"
  End

  It 'reports a missing file'
    When run store_image "$TEST_HOME/none.png" "$STORE" png
    The status should equal 2
    The stderr should equal 'This file is no longer available'
  End

  It 'refuses an image over the size limit'
    export FILES_PLUS_IMAGE_MAX=4
    When run store_image "$TEST_HOME/a.gif" "$STORE" gif
    The status should equal 3
    The stderr should include 'too large'
    The result of function store_files should equal ''
  End

  It 'decodes a Base64 image and removes the download'
    printf 'GIF89a picture' | base64 > "$TEST_HOME/in.b64"
    When run store_image "$TEST_HOME/in.b64" "$STORE" gif decode
    The output should equal "$A_NAME"
    The contents of file "$STORE/$A_NAME" should equal 'GIF89a picture'
    The path "$TEST_HOME/in.b64" should not be exist
    The result of function store_files should equal "$A_NAME "
  End

  It 'reports Base64 it cannot decode and leaves nothing behind'
    printf 'not base64!!' > "$TEST_HOME/in.b64"
    When run store_image "$TEST_HOME/in.b64" "$STORE" gif decode
    The status should equal 1
    The stderr should equal 'Cannot decode the image'
    The path "$TEST_HOME/in.b64" should not be exist
    The result of function store_files should equal ''
  End

  It 'keeps only the newest images'
    export FILES_PLUS_IMAGE_KEEP=2
    for n in 1 2; do
      printf 'image %s' "$n" > "$TEST_HOME/$n.png"
      store_image "$TEST_HOME/$n.png" "$STORE" png > /dev/null
      touch -t "20200101000$n" "$STORE/$(sha1 "image $n").png"
    done
    printf 'image 3' > "$TEST_HOME/3.png"
    When run store_image "$TEST_HOME/3.png" "$STORE" png
    The output should equal "$(sha1 'image 3').png"
    The path "$STORE/$(sha1 'image 1').png" should not be exist
    The path "$STORE/$(sha1 'image 2').png" should be exist
    The path "$STORE/$(sha1 'image 3').png" should be exist
  End
End
