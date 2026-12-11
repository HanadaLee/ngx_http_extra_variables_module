# ngx_http_extra_variables_module

A collection of extra variables for NGINX. Used to meet logging or other needs.

Variables marked with * require additional core support. The bundled patches provide request measurements, upstream timing, local endpoints, and TLS variables. Extended cache variables require separate core support.

## Embedded Variables

### \$request_path
Original request path (without arguments).

### \$request_args
Original request arguments.

### \$request_is_args
“?” if original request uri has arguments, or an empty string otherwise.

### \$request_has_args
"&" if original request uri has arguments, or "?" otherwise.

### \$request_arg_*name*
argument `name` in the original request line. 

### \$current_uri
Full current uri (with arguments), normalized.

The value of $current_uri may change during request processing, e.g. when doing internal redirects, or when using index files.

### \$current_path
Current path (without arguments), normalized.

The value of $current_path is the same as $uri. it may change during request processing, e.g. when doing internal redirects, or when using index files.

### \$escaped_current_uri
Full current uri in request (with arguments), normalized and escaped again.

The value of $escaped_current_uri may change during request processing, e.g. when doing internal redirects, or when using index files.

### \$escaped_current_path
Current path in request (without arguments), normalized and escaped again.

The value of $normalized_current_uri_path may change during request processing, e.g. when doing internal redirects, or when using index files.

### \$has_args
"&" if a request line has arguments, or "?" otherwise.

### \$redirected_uri
original request uri if it is valid, and has not been redirected.
Otherwise, it will be full current uri in request (with arguments), normalized and escaped again.

`rewrite`, `internal_redirect`, `error_page` and other directives that can trigger internal redirection can change value of this variable.

### \$redirected_path
original request path if it is valid, and has not been redirected.
Otherwise, it will be full current path in request (without arguments), normalized and escaped again.

`rewrite`, `internal_redirect`, `error_page` and other directives that can trigger internal redirection can change value of this variable.

### \$dollar
A literal dollar sign.

### \$sec
Current time in seconds.

### \$ext
The extension from \$uri.

### \$is_valid_unparsed_uri
"1" if the original request uri is valid, and has not been redirected, or "0" otherwise.

### \$is_internal
"1" if the current request is an "internal request", i.e., a request initiated from inside the current Nginx server instead of from the client side, or "0" otherwise.

### \$is_subrequest
"1" if the current request is an Nginx subrequest, or "0" otherwise.

### \$redirects
The number of internal redirects performed by the current request.

### \$subrequests
The nesting depth of the current request: `0` for the main request, `1` for its direct subrequests, and so on.

### \$connection_reused
"r" if this is the second or a later request on the client connection, or "." for the first request. Empty if there is no client connection. The request number follows `$connection_requests`, including for HTTP/2 and HTTP/3 streams.

### \$connection_established_msec
Connection established timestamp in seconds with the milliseconds resolution.

### \$request_created_msec
Request created timestamp in seconds with the milliseconds resolution.

### \$response_header_sent_msec *
Response header sent timestamp in seconds with the milliseconds resolution.

### \$request_handling_time *
Keeps time spent on handling request internally from receiving the request to sending the response header to the client.

### \$response_body_time *
Keeps time spent on sending the response body to the client.

### \$request_header_length *
Keeps the length of the request header in bytes.

### \$request_body_length *
Keeps the length of the request body in bytes.

### \$hostname_uppercase
Uppercase host name.

### \$hostname_lowercase
Lowercase host name.

### \$time_rfc1123
Local time in the rfc 1123 standard format. the time format is consistent with the http `Date` header.

### \$upstream_method *
Upstream method, usually “GET” or “POST”.

### \$upstream_scheme
Upstream scheme, "http" or "https".

### \$upstream_uri
Full upstream request uri.

### \$upstream_last_addr
Keeps the IP address and port, or the path to the UNIX-domain socket of the latest upstream server.

### \$upstream_local_addr *
Local IP address and port used for each upstream connection attempt, in the same order as `$upstream_addr`. IPv6 addresses are enclosed in brackets. Commas separate attempts and colons separate upstream groups. A missing IP endpoint is shown as `-` in a list.

### \$upstream_last_local_addr *
Local IP address and port of the latest upstream attempt. Empty if no IP endpoint was assigned or the upstream uses a UNIX-domain socket.

### \$upstream_last_status
Keeps status code of the response obtained from the latest upstream server.

### \$upstream_connection_reused *
"r" if the latest upstream attempt reused a keepalive connection, or "." if it opened a new connection. The value is empty before an upstream peer is selected or if no peer is available. TLS session resumption on a new connection returns ".".

### \$upstream_ssl_server_name *
Server name sent to the upstream through SNI.

### \$upstream_ssl_session_reused *
"r" if the upstream TLS session was resumed, or "." otherwise. Reusing an existing keepalive connection preserves the result of its original handshake.

### \$upstream_ssl_protocol *
Protocol of the upstream TLS connection.

### \$upstream_ssl_verify *
Result of the native upstream certificate verification: "SUCCESS", "FAILED:reason", or "NONE" if verification was disabled. "UNKNOWN" means that the verification result was not recorded. Hostname mismatches are reported as "FAILED:hostname mismatch".

### \$upstream_ssl_cipher *
Cipher of the upstream TLS connection.

The upstream TLS variables describe the current or latest connection attempt after its TLS handshake completes. They are empty for a non-TLS attempt or an incomplete handshake. They do not retain results from an earlier failed attempt.

### \$upstream_tries
Number of upstream connection attempts. Only attempts with a valid address are counted (address not "-"). Returns "0" if no upstream attempts were made.

### \$upstream_start_msec *
Keeps timestamp of upstream starts; the time is kept in seconds with millisecond resolution. Times of several responses are separated by commas and colons like addresses in the $upstream_addr variable.

### \$upstream_last_start_msec *
Keeps timestamp of latest upstream starts; the time is kept in seconds with millisecond resolution.

### \$upstream_ssl_start_msec *
Keeps timestamp of upstream ssl handshake starts; the time is kept in seconds with millisecond resolution. Times of several responses are separated by commas and colons like addresses in the $upstream_addr variable.

### \$upstream_last_ssl_start_msec *
Keeps timestamp of latest upstream ssl handshake starts; the time is kept in seconds with millisecond resolution.

### \$upstream_send_start_msec *
Keeps timestamp of upstream request send starts; the time is kept in seconds with millisecond resolution. Times of several responses are separated by commas and colons like addresses in the $upstream_addr variable.

### \$upstream_last_send_start_msec *
Keeps timestamp of latest upstream request send starts; the time is kept in seconds with millisecond resolution.

### \$upstream_send_end_msec *
Keeps timestamp of upstream request send ends; the time is kept in seconds with millisecond resolution. Times of several responses are separated by commas and colons like addresses in the $upstream_addr variable.

### \$upstream_last_send_end_msec *
Keeps timestamp of latest upstream request send ends; the time is kept in seconds with millisecond resolution.

### \$upstream_header_msec
Keeps timestamp of upstream response header sent; the time is kept in seconds with millisecond resolution. Times of several responses are separated by commas and colons like addresses in the $upstream_addr variable.

### \$upstream_last_header_msec
Keeps timestamp of latest upstream response header sent; the time is kept in seconds with millisecond resolution.

### \$upstream_end_msec
Keeps timestamp of upstream response sent or abnormal interruption; the time is kept in seconds with millisecond resolution. Times of several responses are separated by commas and colons like addresses in the $upstream_addr variable.

### \$upstream_last_end_msec
Keeps timestamp of latest upstream response sent or abnormal interruption; the time is kept in seconds with millisecond resolution.

### \$upstream_last_connect_time
Keeps time spent on establishing a connection with the upstream server; the time is kept in seconds with millisecond resolution. In case of SSL, includes time spent on handshake.

### \$upstream_transport_connect_time *
Keeps time spent on establishing a connection with the upstream server; the time is kept in seconds with millisecond resolution. In case of SSL, does not include time spent on handshake. Times of several connections are separated by commas and colons like addresses in the $upstream_addr variable.

### \$upstream_last_transport_connect_time *
Keeps time spent on establishing a connection with the upstream server; the time is kept in seconds with millisecond resolution. In case of SSL, does not include time spent on handshake.

### \$upstream_ssl_time *
Keeps time spent on upstream ssl handshake; the time is kept in seconds with millisecond resolution. Note that this timing starts only after receiving the upstream request header. Times of several ssl connections are separated by commas and colons like addresses in the $upstream_addr variable.

### \$upstream_last_ssl_time *
Keeps time spent on latest upstream ssl handshake; the time is kept in seconds with millisecond resolution. Note that this timing starts only after receiving the upstream request header.

### \$upstream_send_time *
Keeps time spent on sending request to the upstream server; the time is kept in seconds with millisecond resolution. Times of several send requests are separated by commas and colons like addresses in the $upstream_addr variable.

### \$upstream_last_send_time *
Keeps time spent on sending request to the latest upstream server; the time is kept in seconds with millisecond resolution.

### \$upstream_read_time *
Keeps time spent on reading response from the upstream server; the time is kept in seconds with millisecond resolution. Note that this timing starts only after receiving the upstream request header. Times of several responses are separated by commas and colons like addresses in the $upstream_addr variable.

### \$upstream_last_read_time *
Keeps time spent on reading response from the latest upstream server; the time is kept in seconds with millisecond resolution. Note that this timing starts only after receiving the upstream request header.

### \$upstream_last_header_time
Keeps time spent on receiving the response header from the latest upstream server; the time is kept in seconds with millisecond resolution.

### \$upstream_last_response_time
Keeps time spent on receiving the response from the latest upstream server; the time is kept in seconds with millisecond resolution.

### \$upstream_last_response_length
Keeps the length of the response obtained from the latest upstream server; the length is kept in bytes.

### \$upstream_total_response_length
The total length of the responses obtained from all upstream servers; the length is kept in bytes.

### \$upstream_last_bytes_received
Number of bytes received from the latest upstream server.

### \$upstream_total_bytes_received
Total number of bytes received from all upstream servers.

### \$upstream_last_bytes_sent
Number of bytes sent to the latest upstream server.

### \$upstream_total_bytes_sent
Total number of bytes sent to all upstream servers.

### \$upstream_cacheable
"1" if the upstream request is cacheable, or "0" otherwise. it will be empty when the upstream request has not yet been established, do not use it in the early phase of the request (such as the rewrite or access phase).

### \$upstream_cache_key
The cache key being used.

### \$upstream_cache_crc32
The crc32 checksum of cache key.

### \$upstream_cache_hash
MD5 hash of the current cache key. Returns variant cache key hash when present, otherwise matches `$upstream_cache_main_hash`.

### \$upstream_cache_main_hash
MD5 hash of the main cache key (without variant characteristics).

### \$upstream_cache_variant_hash
MD5 hash of variant-specific cache key generated when using `Vary` header-based caching.

### \$upstream_cache_file
The file path of upstream cache.

### \$upstream_cache_age
Age of the cache item.

### \$upstream_cache_create_sec
Cache create time. unix time.

### \$upstream_cache_create_date
Cache create time. the time format is consistent with the http `Date` header.

### \$upstream_cache_expire_sec
Cache expire time. unix time.

### \$upstream_cache_expire_date
Cache expire time. the time format is consistent with the http `Date` header.

### \$upstream_cache_ttl
Cache ttl.

### \$upstream_cache_max_age
Cache max age.

## Variables related to time-spent measurement

The following is some timestamp calculation logic. The variables calculated using $msec have accurate values only when used in the access logs. Their values may not be accurate if used outside the log phase.

- \$connection_time = \$msec - \$connection_established_msec (connections may be reused)
- \$request_handling_time = \$response_header_sent_msec - \$request_created_msec
- \$response_body_time = \$msec - \$response_header_sent_msec
- \$request_time = \$msec - \$request_created_msec

- \$upstream_last_transport_connect_time = \$upstream_last_ssl_start_msec - \$upstream_last_start_msec (with ssl)
- \$upstream_last_transport_connect_time = \$upstream_last_send_start_msec - \$upstream_last_start_msec (without ssl)

- \$upstream_last_ssl_time = \$upstream_last_send_start_msec - \$upstream_last_ssl_start_msec
- \$upstream_last_send_time = \$upstream_last_send_end_msec - \$upstream_last_send_start_msec
- \$upstream_last_read_time = \$upstream_last_end_msec - \$upstream_last_header_msec

- \$upstream_last_header_time = \$upstream_last_header_msec - \$upstream_last_start_msec
- \$upstream_last_response_time = \$upstream_last_end_msec - \$upstream_last_start_msec

## Request measurements

The bundled patch provides request measurements and upstream timing variables on nginx 1.31.8:

```sh
bash /path/to/ngx_http_extra_variables_module/util/apply-nginx-patches.sh /path/to/nginx
```

Basic variables work without this patch. Build the module statically with `--add-module`; dynamic modules are not supported.

## Testing

The test suite uses the `Test::Nginx` framework from the nginx-tests
repository. Build NGINX with this module, the HTTP proxy and cache modules,
and `ngx_expr_module` when running the condition tests:

```sh
cd /path/to/nginx-1.31.3
./configure --add-module=/path/to/ngx_expr_module \
    --add-module=/path/to/ngx_http_extra_variables_module
make -j2
```

Run the module tests with:

```sh
TEST_NGINX_BINARY=/path/to/nginx-1.31.3/objs/nginx \
    prove -I /path/to/nginx-tests/lib t
```


# Author

Jonathan Kolb
Hanada im@hanada.info

# License

This Nginx module is licensed under [BSD 2-Clause License](LICENSE).
