from hashlib import sha256
from ipaddress import IPv4Address
from logging import getLogger
from ssl import get_server_certificate
from subprocess import run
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


class DaneGuard(BaseProcessor):
    '''Publishes `_25._tcp.<host>` TLSA records only if they include the key <host> actually serves, so deploying
    the records before the mailserver serves the key can't lock DANE senders out: otherwise (or if <host> can't be
    reached) the records already published stay. Removing them all is always allowed, senders then fall back to
    normal STARTTLS. The key is read on port 443: nginx uses the same certificate there as Postfix on 25,
    which home connections block outgoing.'''

    def __init__(self, id, port=443):
        super().__init__(id)
        self.port = port
        self.log = getLogger(f'DaneGuard[{id}]')

    def _served(self, host):
        pem = get_server_certificate((host, self.port), timeout=10)
        pubkey = run(['openssl', 'x509', '-noout', '-pubkey'], input=pem.encode(), capture_output=True, check=True)
        der = run(['openssl', 'pkey', '-pubin', '-outform', 'DER'], input=pubkey.stdout, capture_output=True, check=True)
        return sha256(der.stdout).hexdigest()

    def process_source_and_target_zones(self, desired, existing, target):
        published = {(r.name, r._type): r for r in existing.records}
        for record in list(desired.records):
            if record._type != 'TLSA' or not record.name.startswith('_25._tcp.'):
                continue
            host = record.fqdn[len('_25._tcp.') : -1]
            pinned = {
                v.certificate_association_data.lower()
                for v in record.values
                if (v.certificate_usage, v.selector, v.matching_type) == (3, 1, 1)
            }
            try:
                served = self._served(host)
            except Exception as e:
                self.log.warning('%s: served key unknown (%s), keeping the published TLSA records', host, e)
                served = None
            if served in pinned:
                continue
            if served:
                self.log.warning('%s serves %s, which no new TLSA record has: keeping the published ones', host, served)
            desired.remove_record(record)
            if (record.name, 'TLSA') in published:
                desired.add_record(published[(record.name, 'TLSA')].copy(zone=desired), replace=True)
        return desired, existing

