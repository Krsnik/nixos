import os  # pylint: disable=unused-import
import sys
import argparse
import shutil


def parse_args(args: list[str]):
    def formatter(prog):
        return argparse.ArgumentDefaultsHelpFormatter(prog, max_help_position=shutil.get_terminal_size().columns)

    parser = argparse.ArgumentParser(formatter_class=formatter)

    # parser.add_argument(
    #     '-c', '--config', type=argparse.FileType('r'),
    #     default=os.environ['MY_PROJECT_OPTION'] if 'MY_PROJECT_OPTION' in os.environ else './config.json',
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
