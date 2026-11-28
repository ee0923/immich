#!/usr/bin/env python3
"""Inspect packaged Immich backup rules by resource ID, including shortened paths."""
import argparse
from pathlib import Path
import re
import subprocess
import xml.etree.ElementTree as ET

STORAGE_DOMAINS = {'root', 'file', 'database', 'sharedpref', 'external',
                   'device_root', 'device_file', 'device_database', 'device_sharedpref'}


def backup_tree(dump):
    """Parse aapt2 element indentation and quoted backup-rule attributes."""
    stack = []
    root = None
    for line in dump.splitlines():
        element = re.match(r'^(\s*)E: ([\w-]+)\b', line)
        if element:
            indent, name = element.groups()
            while stack and stack[-1][0] >= len(indent):
                stack.pop()
            node = ET.Element(name)
            if stack:
                stack[-1][1].append(node)
            elif root is None:
                root = node
            else:
                raise ValueError('backup rules contain multiple root elements')
            stack.append((len(indent), node))
        else:
            attribute = re.match(r'^\s*A: ([\w-]+)="([^\"]*)"', line)
            if attribute and stack:
                stack[-1][1].set(*attribute.groups())
    return root


def verify_backup_rules(tool, path, manifest):
    reference = re.search(r'android:dataExtractionRules[^\n=]*=@(0x[\da-fA-F]+)\b', manifest)
    if not reference:
        raise ValueError('packaged manifest is missing dataExtractionRules reference')
    resources = subprocess.check_output([tool, 'dump', 'resources', str(path)], text=True)
    block = re.search(r'(?m)^\s*resource ' + re.escape(reference[1]) +
                      r' xml/data_extraction_rules\s*\n((?:(?!\s*resource\b)[^\n]*\n?)*)', resources)
    files = re.findall(r'\(file\) (\S+) type=XML', block[1]) if block else []
    if not files:
        raise ValueError('cannot resolve packaged backup rules resource')
    # Inspect every resource configuration, including aapt2 shortened filenames.
    for file in set(files):
        dump = subprocess.check_output([tool, 'dump', 'xmltree', '--file', file, str(path)], text=True)
        root = backup_tree(dump)
        if root is None or root.tag != 'data-extraction-rules':
            raise ValueError('invalid packaged backup rules root')
        if {child.tag for child in root} != {'cloud-backup', 'device-transfer'}:
            raise ValueError('unexpected backup transfer section')
        for section in ('cloud-backup', 'device-transfer'):
            nodes = root.findall(section)
            if len(nodes) != 1:
                raise ValueError(f'backup rules must contain one {section} section')
            exclusions = nodes[0].findall('exclude')
            if (len(exclusions) != len(STORAGE_DOMAINS)
                    or {e.get('domain') for e in exclusions} != STORAGE_DOMAINS
                    or any(e.get('path') != '.' for e in exclusions)
                    or any(child.tag != 'exclude' for child in nodes[0])):
                raise ValueError(f'{section}: backup exclusions must cover all nine storage domains')


def verify_legacy_rules(tool, path, manifest):
    reference = re.search(r'android:fullBackupContent[^\n=]*=@(0x[\da-fA-F]+)\b', manifest)
    if not reference:
        raise ValueError('missing fullBackupContent rules')
    resources = subprocess.check_output([tool, 'dump', 'resources', str(path)], text=True)
    block = re.search(r'(?m)^\s*resource ' + re.escape(reference[1]) + r' xml/backup_rules\s*\n((?:(?!\s*resource\b)[^\n]*\n?)*)', resources)
    files = re.findall(r'\(file\) (\S+) type=XML', block[1]) if block else []
    if not files:
        raise ValueError('cannot resolve legacy backup rules')
    for file in set(files):
        root = backup_tree(subprocess.check_output([tool, 'dump', 'xmltree', '--file', file, str(path)], text=True))
        if root is None or root.tag != 'full-backup-content' or len(root) != len(STORAGE_DOMAINS):
            raise ValueError('invalid legacy backup rules')
        if {e.get('domain') for e in root} != STORAGE_DOMAINS or any(e.tag != 'exclude' or e.get('path') != '.' for e in root):
            raise ValueError('incomplete legacy backup exclusions')
