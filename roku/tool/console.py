#!/usr/bin/env python3
"""Redact credentials/URLs from Roku console output before displaying or saving it."""
import re

def redact(value):
    value=re.sub(r'(?i)(https?://)[^\s<>\"\']+', '[URL redacted]', value)
    value=re.sub(r'(?im)(\bString\b[^\n]*?\bval:)[^\n]*', r'\1[string value redacted]', value)
    value=re.sub(r'(?i)(Authorization|X-Api-Key|api_key|password)(\s*[:=]\s*)[^\s,}]+',r'\1\2[redacted]',value)
    return value
