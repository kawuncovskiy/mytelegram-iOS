"""Host-architecture-aware archive repository rule for macOS (arm64 and x86_64)."""

def _host_archive_impl(rctx):
    is_arm64 = rctx.os.arch in ("aarch64", "arm64")
    url = rctx.attr.arm64_url if is_arm64 else rctx.attr.x86_64_url
    sha256 = rctx.attr.arm64_sha256 if is_arm64 else rctx.attr.x86_64_sha256
    strip_prefix = rctx.attr.arm64_strip_prefix if is_arm64 else rctx.attr.x86_64_strip_prefix
    rctx.download_and_extract(
        url = url,
        sha256 = sha256,
        stripPrefix = strip_prefix,
    )
    if rctx.attr.build_file != None:
        rctx.file("BUILD.bazel", rctx.read(rctx.attr.build_file))
    elif rctx.attr.build_file_content:
        rctx.file("BUILD.bazel", rctx.attr.build_file_content)

host_archive = repository_rule(
    implementation = _host_archive_impl,
    attrs = {
        "arm64_url": attr.string(mandatory = True),
        "arm64_sha256": attr.string(mandatory = True),
        "arm64_strip_prefix": attr.string(default = ""),
        "x86_64_url": attr.string(mandatory = True),
        "x86_64_sha256": attr.string(mandatory = True),
        "x86_64_strip_prefix": attr.string(default = ""),
        "build_file": attr.label(allow_single_file = True),
        "build_file_content": attr.string(default = ""),
    },
)
