const std = @import("std");
const Buffer = @import("../buffer/buffer.zig");

const METHOD = enum { GET, POST, OPTIONS, PUT, PATCH, DELETE, UNKNOWN };

const VERSION = enum { HTTP_1_0, HTTP_1_1, UNKNOWN };

const PARSE_STATUS = enum { PARSE_OK, PARSE_NEED_DATA, PARSE_ERROR };

const BODY_FRAMING = enum { CONTENT_LENGTH, UNTIL_CLOSE };

pub const http_request = struct { method: METHOD, version: VERSION, path: []const u8, path_len: i32, body: []const u8, body_len: i32, keep_alive: bool, raw: *Buffer, body_framing: BODY_FRAMING };

fn parse_request_line(data: *[]u8, http_req: *http_request) ?usize {
    const end_of_line = std.mem.indexOf(u8, data, "\r\n") orelse return null;
    const line = data[0..end_of_line];
    var it = std.mem.splitScalar(u8, line, ' ');
    const method = it.next() orelse return PARSE_STATUS.PARSE_ERROR;
    const path = it.next() orelse return PARSE_STATUS.PARSE_ERROR;
    const version = it.next() orelse return PARSE_STATUS.PARSE_ERROR;

    http_req.method = method;
    http_req.version = version;
    http_req.path = path;

    if (version == VERSION.HTTP_1_1) {
        http_req.keep_alive = true;
    } else {
        http_req.keep_alive = false;
    }
    return end_of_line;
}

fn parse_request_headers(data: *[]u8, http_req: *http_request) ?usize {
    const end_of_headers = std.mem.indexOf(u8, data, "\r\n\r\n") orelse return null;
    const headers_slice = data[0..end_of_headers];
    var it = std.mem.splitSequence(u8, headers_slice, "\r\n");
    while (it.next()) |line| {}
}

pub fn parse_request(buf: *Buffer, http_req: *http_request, bytes_consumed: *usize) PARSE_STATUS {
    const end_of_request_line = parse_request_line(buf.data, http_req) orelse return PARSE_STATUS.PARSE_NEED_DATA;
    const end_of_headers = parse_request_headers(buf.data[end_of_request_line..], http_req) orelse return null;
    if (http_req.body_len > 0) {}
    return PARSE_STATUS.PARSE_OK;
}
