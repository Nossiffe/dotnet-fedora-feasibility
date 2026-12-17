"""Prints, for each assembly, whether its strong-name signature is all zeros (public signing)."""
import struct
import sys
from pathlib import Path


def strong_name_signature(path):
    data = Path(path).read_bytes()
    pe_offset = struct.unpack_from("<I", data, 0x3C)[0]
    optional_header = pe_offset + 24
    magic = struct.unpack_from("<H", data, optional_header)[0]
    data_directories = optional_header + (96 if magic == 0x10B else 112)
    section_count = struct.unpack_from("<H", data, pe_offset + 6)[0]
    optional_header_size = struct.unpack_from("<H", data, pe_offset + 20)[0]
    section_table = optional_header + optional_header_size
    sections = [struct.unpack_from("<8sIIII", data, section_table + index * 40) for index in range(section_count)]

    def file_offset(rva):
        for _, virtual_size, virtual_address, raw_size, raw_pointer in sections:
            if virtual_address <= rva < virtual_address + max(virtual_size, raw_size):
                return rva - virtual_address + raw_pointer
        raise ValueError(f"RVA {rva:#x} is in no section")

    cli_header = file_offset(struct.unpack_from("<I", data, data_directories + 14 * 8)[0])
    flags = struct.unpack_from("<I", data, cli_header + 16)[0]
    signature_rva, signature_size = struct.unpack_from("<II", data, cli_header + 32)

    if signature_rva == 0 or signature_size == 0:
        return bool(flags & 0x8), 0, None

    signature = data[file_offset(signature_rva):file_offset(signature_rva) + signature_size]
    return bool(flags & 0x8), signature_size, all(byte == 0 for byte in signature)


for assembly in sys.argv[1:]:
    signed_flag, size, all_zeros = strong_name_signature(assembly)

    if all_zeros is None:
        kind = "no strong-name signature"
    elif all_zeros:
        kind = "all zeros (public signing)"
    else:
        kind = "not all zeros"

    print(f"{assembly}: StrongNameSigned flag {signed_flag}, {size} bytes, {kind}")
