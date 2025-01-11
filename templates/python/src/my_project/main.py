import os  # pylint: disable=unused-import
import sys
import argparse
import shutil
from typing import Any


def parse_args(args: list[str]):

    class EnvDefault(argparse.Action):
        # Custom action to enable environment variables
        # https://stackoverflow.com/questions/10551117/setting-options-from-environment-variables-when-using-argparse/10551190#10551190
        def __init__(self, envvar: str, const: Any | None = None, default: Any = None, required: bool = True, **kwargs):
            if envvar in os.environ:
                default = os.environ[envvar] if const is None else const

            if const is not None:
                required = False
                kwargs['const'] = const
                kwargs['nargs'] = 0  # no additional arguments are expected

            # Make the argument optional if a default is determined
            if default is not None:
                required = False

            super().__init__(default=default, required=required, **kwargs)

        def __call__(self, parser, namespace, values, option_string=None):
            # If const is defined (store_const behavior), set it directly
            setattr(namespace, self.dest,
                    self.const if self.const is not None else values)

    def formatter(prog):
        return argparse.ArgumentDefaultsHelpFormatter(prog, max_help_position=shutil.get_terminal_size().columns)

    parser = argparse.ArgumentParser(formatter_class=formatter)

    # parser.add_argument(
    #     '-c', '--config', type=argparse.FileType('r'),
    #     action=EnvDefault, envvar='MY_PROJECT_OPTION', default='./config.json',
    #     help='Path to config file in JSON format.'
    # )

    return parser.parse_args(args)


def run(argv: list[str]) -> None:
    # Parse command-line parameters
    args = parse_args(argv)  # pylint: disable=unused-variable

    # Program Logic
    print('Hello World')


def main() -> None:
    run(sys.argv[1:])
