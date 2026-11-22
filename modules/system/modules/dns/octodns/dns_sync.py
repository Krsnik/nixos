from ipaddress import IPv4Address
from urllib.request import urlopen

from octodns.processor.base import BaseProcessor
from octodns.record import Record


class DynamicIpv4(BaseProcessor):
    '''In A records marked with `octodns: {dns-sync: {dynamic: true}}`, replaces
    the placeholder value with this host's current public IPv4 (dynamic DNS),
    looked up once per run; other values stay. A failed lookup raises, so the
    run aborts instead of publishing anything.'''

    def __init__(self, id, placeholder, url='https://api.ipify.org'):
        super().__init__(id)
        self.placeholder = placeholder
        self.url = url
        self._ip = None

    def _lookup(self):
        if self._ip is None:
            with urlopen(self.url, timeout=10) as response:
                # Raises on anything that isn't an IPv4 address.
                self._ip = str(IPv4Address(response.read().decode().strip()))
        return self._ip

    def process_source_zone(self, desired, sources):
        for record in list(desired.records):
            if record._type != 'A' or not record.octodns.get('dns-sync', {}).get('dynamic'):
                continue
            data = record.data
            values = data.pop('values', None) or [data.pop('value')]
            data['type'] = 'A'
            data['values'] = sorted(
                {self._lookup() if v == self.placeholder else v for v in values}
            )
            # The mark is ours; left in, every plan would show it as a change.
            data['octodns'] = {k: v for k, v in data['octodns'].items() if k != 'dns-sync'}
            desired.add_record(
                Record.new(desired, record.name, data, source=record.source),
                replace=True,
            )
        return desired
