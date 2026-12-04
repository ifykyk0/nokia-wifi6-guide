#!/usr/bin/env python3
"""Single entry point for the Wi-Fi 6 enable guide tools.

Commands:
    wifi6tool build [-o ax_delta.tar] [--two-g N] [--five-g N]
    wifi6tool serve --port 7754 --serial SERIAL \
        --download http://HOST:7754/ax_delta.tar \
        --download-type "3 Vendor Configuration File" --serve-dir .

The frozen release build is ``wifi6tool.exe`` and accepts the same
arguments.
"""

import argparse
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import build_cfg_tar  # noqa: E402
import fake_acs  # noqa: E402


HELP = """wifi6tool - Nokia Wi-Fi 6 (802.11ax) enable helper

Usage:
  wifi6tool build [-o ax_delta.tar] [--two-g N] [--five-g N]
  wifi6tool serve --port 7754 --serial SERIAL
                  --download http://HOST:7754/ax_delta.tar
                  --download-type "3 Vendor Configuration File"
                  --serve-dir .

Run "wifi6tool build --help" or "wifi6tool serve --help" for details.
"""


def main(argv=None):
    argv = list(sys.argv[1:] if argv is None else argv)
    if not argv or argv[0] in ("-h", "--help", "help"):
        print(HELP)
        return 0

    command, rest = argv[0], argv[1:]

    if command == "build":
        parser = argparse.ArgumentParser(prog="wifi6tool build",
                                         description="Build the CFG delta tar")
        parser.add_argument("-o", "--output", default="ax_delta.tar")
        parser.add_argument("--two-g", type=int, default=4)
        parser.add_argument("--five-g", type=int, default=6)
        parser.add_argument("--two-g-standard", default=build_cfg_tar.DEFAULT_2G_STD)
        parser.add_argument("--five-g-standard", default=build_cfg_tar.DEFAULT_5G_STD)
        parser.add_argument("--member", default="CFG")
        args = parser.parse_args(rest)
        build_cfg_tar.build(args.output, args.two_g, args.five_g,
                            args.two_g_standard, args.five_g_standard,
                            args.member)
        return 0

    if command == "serve":
        if rest and rest[0] in ("-h", "--help"):
            print(HELP)
            return 0
        fake_acs.main(rest)
        return 0

    print("unknown command %r\n" % command, file=sys.stderr)
    print(HELP, file=sys.stderr)
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
