const std = @import("std");
const Buffer = @import("../buffer/buffer.zig").Buffer;

const METHOD = enum { GET, POST, OPTIONS, PUT, PATCH, DELETE, UNKNOWN };

const VERSION = enum { HTTP_1_0, HTTP_1_1, UNKNOWN };

const PARSE_STATUS = enum { PARSE_OK, PARSE_NEED_DATA, PARSE_ERROR };

const BODY_FRAMING = enum { CONTENT_LENGTH, UNTIL_CLOSE };

pub const http_request = struct { method: METHOD, version: VERSION, path: []const u8, body_len: i32 = 0, keep_alive: bool = false };

fn set_method(http_req: *http_request, method: []const u8) PARSE_STATUS {
    http_req.method = std.meta.stringToEnum(METHOD, method) orelse return PARSE_STATUS.PARSE_ERROR;
    return PARSE_STATUS.PARSE_OK;
}

fn set_version(http_req: *http_request, version: []const u8) PARSE_STATUS {
    if (std.ascii.eqlIgnoreCase(version, "HTTP/1.1")) {
        http_req.version = VERSION.HTTP_1_1;
    } else if (std.ascii.eqlIgnoreCase(version, "HTTP/1.0")) {
        http_req.version = VERSION.HTTP_1_0;
    } else {
        return PARSE_STATUS.PARSE_ERROR;
    }
    return PARSE_STATUS.PARSE_OK;
}

fn parse_request_line(data: []u8, http_req: *http_request, bytes_consumed: *usize) PARSE_STATUS {
    const end_of_line = std.mem.indexOf(u8, data, "\r\n") orelse return PARSE_STATUS.PARSE_NEED_DATA;
    const line = data[0..end_of_line];
    var it = std.mem.splitScalar(u8, line, ' ');
    const method = it.next() orelse return PARSE_STATUS.PARSE_ERROR;
    const path = it.next() orelse return PARSE_STATUS.PARSE_ERROR;
    const version = it.next() orelse return PARSE_STATUS.PARSE_ERROR;

    if (set_method(http_req, method) != PARSE_STATUS.PARSE_OK) return PARSE_STATUS.PARSE_ERROR;
    if (set_version(http_req, version) != PARSE_STATUS.PARSE_OK) return PARSE_STATUS.PARSE_ERROR;
    http_req.path = path;

    if (http_req.version == VERSION.HTTP_1_1) {
        http_req.keep_alive = true;
    } else {
        http_req.keep_alive = false;
    }
    bytes_consumed.* += end_of_line + 2;
    return PARSE_STATUS.PARSE_OK;
}

fn parse_request_headers(data: []u8, http_req: *http_request, bytes_consumed: *usize) PARSE_STATUS {
    const end_of_headers = std.mem.indexOf(u8, data, "\r\n\r\n") orelse return PARSE_STATUS.PARSE_NEED_DATA;
    const headers_slice = data[0..end_of_headers];
    var it = std.mem.splitSequence(u8, headers_slice, "\r\n");
    while (it.next()) |line| {
        const name, const value = std.mem.cutScalar(u8, line, ':') orelse return PARSE_STATUS.PARSE_ERROR;
        if (std.ascii.eqlIgnoreCase(name, "content-length")) {
            const trimed_value = std.mem.trim(u8, value, " ");
            const n = std.fmt.parseInt(u8, trimed_value, 10) catch {
                return PARSE_STATUS.PARSE_ERROR;
            };
            if (n < 0) return PARSE_STATUS.PARSE_ERROR;
            http_req.body_len = n;
        } else if (std.ascii.eqlIgnoreCase(name, "connection")) {
            const trimed_value = std.mem.trim(u8, value, " ");
            if (std.ascii.eqlIgnoreCase(trimed_value, "keep-alive")) {
                http_req.keep_alive = true;
            } else {
                http_req.keep_alive = false;
            }
        }
    }
    bytes_consumed.* += end_of_headers + 4;
    return PARSE_STATUS.PARSE_OK;
}

pub fn parse_request(buf: *const Buffer, http_req: *http_request, bytes_consumed: *usize) PARSE_STATUS {
    var non_body_bytes_consumed: usize = 0;
    const request_line_status = parse_request_line(buf.data, http_req, &non_body_bytes_consumed);
    if (request_line_status != PARSE_STATUS.PARSE_OK) return request_line_status;
    const parse_headers_status = parse_request_headers(buf.data[non_body_bytes_consumed..], http_req, &non_body_bytes_consumed);
    if (parse_headers_status != PARSE_STATUS.PARSE_OK) return parse_headers_status;
    bytes_consumed.* += non_body_bytes_consumed;
    return PARSE_STATUS.PARSE_OK;
}

test "parse_request_line: should return PARSE_OK for success path" {
    var bytes = "GET /some_path HTTP/1.1\r\n".*;
    var http_req: http_request = undefined;
    var consumed: usize = 0;
    const status = parse_request_line(&bytes, &http_req, &consumed);
    try std.testing.expectEqual(status, PARSE_STATUS.PARSE_OK);
    try std.testing.expectEqual(http_req.method, METHOD.GET);
    try std.testing.expectEqual(http_req.version, VERSION.HTTP_1_1);
    try std.testing.expectEqual(consumed, bytes.len);
}

test "parse_request_line: should return PARSE_ERROR when method is wrong" {
    var bytes = "POT /some_path HTTP/1.1\r\n".*;
    var http_req: http_request = undefined;
    var consumed: usize = 0;
    const status = parse_request_line(&bytes, &http_req, &consumed);
    try std.testing.expectEqual(status, PARSE_STATUS.PARSE_ERROR);
}

test "parse_request_line: should return PARSE_ERROR when version is wrong" {
    var bytes = "POST /some_path HTTP/1.2\r\n".*;
    var http_req: http_request = undefined;
    var consumed: usize = 0;
    const status = parse_request_line(&bytes, &http_req, &consumed);
    try std.testing.expectEqual(status, PARSE_STATUS.PARSE_ERROR);
}

test "parse_request_line: should set correct value for bytes_consumed" {
    var bytes = "POST /some_path HTTP/1.1\r\n".*;
    var http_req: http_request = undefined;
    var consumed: usize = 0;
    const status = parse_request_line(&bytes, &http_req, &consumed);
    try std.testing.expectEqual(status, PARSE_STATUS.PARSE_OK);
    try std.testing.expectEqual(consumed, bytes.len);
}

test "parse_request_line: should return PARSE_ERROR when request line is malformed" {
    var bytes = "POST /some_path\r\n".*;
    var http_req: http_request = undefined;
    var consumed: usize = 0;
    const status = parse_request_line(&bytes, &http_req, &consumed);
    try std.testing.expectEqual(status, PARSE_STATUS.PARSE_ERROR);
}

test "parse_request_headers: should return PARSE_OK when success path" {
    var bytes = ("Host: localhost:3000\r\n" ++
        "Content-length: 42\r\n" ++
        "connection: keep-alive\r\n" ++
        "\r\n").*;
    var consumed: usize = 0;
    var http_req: http_request = undefined;
    const status = parse_request_headers(&bytes, &http_req, &consumed);
    try std.testing.expectEqual(status, PARSE_STATUS.PARSE_OK);
    try std.testing.expectEqual(http_req.body_len, 42);
    try std.testing.expectEqual(http_req.keep_alive, true);
}

test "parse_request_headers: should return PARSE_NEED_DATA when \r\n not found" {
    var bytes = ("Host: localhost:3000\r\n" ++
        "Content-length: 42\r\n").*;
    var consumed: usize = 0;
    var http_req: http_request = undefined;
    const status = parse_request_headers(&bytes, &http_req, &consumed);
    try std.testing.expectEqual(status, PARSE_STATUS.PARSE_NEED_DATA);
}

test "parse_request_headers: should return PARSE_ERROR when headers are malformed" {
    var bytes = ("Host: localhost:3000\r\n" ++
        "Content-length: ab\r\n" ++
        "connection: keep-alive\r\n" ++
        "\r\n").*;
    var consumed: usize = 0;
    var http_req: http_request = undefined;
    const status = parse_request_headers(&bytes, &http_req, &consumed);
    try std.testing.expectEqual(status, PARSE_STATUS.PARSE_ERROR);
}

test "parse_request_headers: should set correct value for bytes_consumed" {
    var bytes = ("Host: localhost:3000\r\n" ++
        "Content-length: 42\r\n" ++
        "connection: keep-alive\r\n" ++
        "\r\n").*;
    var consumed: usize = 0;
    var http_req: http_request = undefined;
    const status = parse_request_headers(&bytes, &http_req, &consumed);
    try std.testing.expectEqual(status, PARSE_STATUS.PARSE_OK);
    try std.testing.expectEqual(consumed, bytes.len);
}

test "parse_request: should return PARSE_OK when success path" {
    var bytes = ("GET /some_path HTTP/1.1\r\n" ++ "Host: localhost:3000\r\n" ++
        "Content-length: 42\r\n" ++
        "connection: keep-alive\r\n" ++
        "\r\n").*;
    const buffer: Buffer = .{ .data = &bytes, .cap = 4096 };
    var consumed: usize = 0;
    var http_req: http_request = undefined;
    const status = parse_request(&buffer, &http_req, &consumed);
    try std.testing.expectEqual(PARSE_STATUS.PARSE_OK, status);
    try std.testing.expectEqual(METHOD.GET, http_req.method);
    try std.testing.expectEqual(bytes.len, consumed);
}

test "parse_request: should return PARSE_NEED_DATA when success path" {
    var bytes = ("GET /some_path HTTP/1.1\r\n" ++ "Host: localhost:3000\r\n" ++
        "Content-length: 42\r\n").*;
    const buffer: Buffer = .{ .data = &bytes, .cap = 4096 };
    var consumed: usize = 0;
    var http_req: http_request = undefined;
    const status = parse_request(&buffer, &http_req, &consumed);
    try std.testing.expectEqual(PARSE_STATUS.PARSE_NEED_DATA, status);
    try std.testing.expectEqual(METHOD.GET, http_req.method);
}
