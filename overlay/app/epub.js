/*
 * Reads files out of an EPUB (a zip) with Node's zlib only. Light novel
 * reader, main process side.
 */
'use strict';

const fs = require('fs');
const zlib = require('zlib');

const MAX_FILE = 200 * 1024 * 1024;

class Epub {
    constructor(file) {
        this.fd = fs.openSync(file, 'r');
        this.entries = new Map();
        try {
            this.readDirectory(fs.fstatSync(this.fd).size);
        } catch (e) {
            this.close();
            throw e;
        }
    }

    bytes(pos, length) {
        const buffer = Buffer.alloc(length);
        if (fs.readSync(this.fd, buffer, 0, length, pos) !== length) {
            throw new Error('The file is incomplete');
        }
        return buffer;
    }

    readDirectory(size) {
        const tailLength = Math.min(size, 65557);
        const tail = this.bytes(size - tailLength, tailLength);
        const end = tail.lastIndexOf(Buffer.from([0x50, 0x4b, 5, 6]));
        if (end < 0) {
            throw new Error('Not a complete EPUB (still downloading?)');
        }
        const dir = this.bytes(tail.readUInt32LE(end + 16), tail.readUInt32LE(end + 12));
        for (let p = 0; p + 46 <= dir.length && dir.readUInt32LE(p) === 0x02014b50;) {
            const nameLength = dir.readUInt16LE(p + 28);
            this.entries.set(dir.toString('utf8', p + 46, p + 46 + nameLength), {
                method: dir.readUInt16LE(p + 10), packed: dir.readUInt32LE(p + 20),
                size: dir.readUInt32LE(p + 24), offset: dir.readUInt32LE(p + 42)
            });
            p += 46 + nameLength + dir.readUInt16LE(p + 30) + dir.readUInt16LE(p + 32);
        }
    }

    names() {
        return [...this.entries.keys()];
    }

    read(name) {
        const entry = this.entries.get(name);
        if (!entry) {
            return null;
        }
        if (entry.size > MAX_FILE || entry.packed > MAX_FILE) {
            throw new Error('Too large: ' + name);
        }
        const head = this.bytes(entry.offset, 30);
        if (head.readUInt32LE(0) !== 0x04034b50) {
            throw new Error('Damaged EPUB (still downloading?)');
        }
        const data = this.bytes(entry.offset + 30 + head.readUInt16LE(26) + head.readUInt16LE(28), entry.packed);
        if (entry.method === 0) {
            return data;
        }
        if (entry.method !== 8) {
            throw new Error('Unknown compression in ' + name);
        }
        return zlib.inflateRawSync(data, { maxOutputLength: MAX_FILE });
    }

    close() {
        if (this.fd !== null) {
            fs.closeSync(this.fd);
            this.fd = null;
        }
    }
}

module.exports = { Epub };
