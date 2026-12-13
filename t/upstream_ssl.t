#!/usr/bin/perl

# Current upstream TLS values remain available after releasing the peer.

use warnings;
use strict;
use Test::More;

BEGIN { use FindBin; chdir($FindBin::Bin); }
use Test::Nginx;

plan(skip_all => 'requires upstream SSL variables core patch')
    if defined $ENV{TEST_NGINX_UPSTREAM_SSL_VARIABLES}
        && !$ENV{TEST_NGINX_UPSTREAM_SSL_VARIABLES};

my $t = Test::Nginx->new()->has(qw/http http_ssl proxy grpc rewrite
    socket_ssl ngx_http_extra_variables_module/)->has_daemon('openssl');
my @fields = qw/upstream_ssl_server_name
    upstream_ssl_session_reused upstream_ssl_protocol upstream_ssl_verify
    upstream_ssl_cipher/;
my $d = $t->testdir();
my $dynamic = $ENV{TEST_NGINX_PROXY_DYNAMIC};
$t->plan(98 + ($dynamic ? 2 : 0));
my $config = <<'EOF';
%%TEST_GLOBALS%%
daemon off;
events {}
http {
    %%TEST_GLOBALS_HTTP%%
    %%DYNAMIC_POOL%%
    log_format tls '$uri|FIELDS|$upstream_tries|$upstream_http_x_requests|$upstream_connection_reused|$upstream_http_x_name';
    variables_hash_max_size 2048;
    variables_hash_bucket_size 128;
    ssl_certificate cert.pem;
    ssl_certificate_key key.pem;
    ssl_session_cache shared:TLS:1m;
    ssl_session_tickets off;
    ssl_protocols TLSv1.2;
    upstream persistent {
        server 127.0.0.1:8443;
        keepalive 1;
    }
    upstream resumed {
        server 127.0.0.1:8443;
        keepalive 0;
    }
    upstream cleartext {
        server 127.0.0.1:8081;
        keepalive 1;
    }
    upstream unavailable {
        server 127.0.0.1:8999 down;
    }
    upstream retry {
        server 127.0.0.1:8443 max_fails=0;
        server 127.0.0.1:8999 backup;
    }
    server {
        listen 127.0.0.1:8080;
        access_log %%TESTDIR%%/tls.log tls;
        proxy_ssl_name origin.test;
        proxy_ssl_server_name on;
        proxy_ssl_verify on;
        proxy_ssl_trusted_certificate cert.pem;
        proxy_ssl_protocols TLSv1.2;
        proxy_ssl_session_reuse off;
        grpc_ssl_name origin.test;
        grpc_ssl_server_name on;
        grpc_ssl_verify on;
        grpc_ssl_trusted_certificate cert.pem;
        grpc_ssl_protocols TLSv1.2;
        proxy_http_version 1.1;
        proxy_set_header Connection "";
        proxy_set_header X-Before '$upstream_ssl_protocol';
        add_header X-SNI $upstream_ssl_server_name;
        add_header X-TLS '$upstream_ssl_server_name|$upstream_ssl_protocol';
        location /tls { proxy_pass https://127.0.0.1:8443; }
        %%DYNAMIC_LOCATION%%
        location /off {
            proxy_ssl_verify off;
            proxy_pass https://127.0.0.1:8443;
        }
        location /no_sni {
            proxy_ssl_server_name off;
            proxy_pass https://127.0.0.1:8443;
        }
        location /keep { proxy_pass https://persistent; }
        location /other_keep {
            proxy_ssl_name other.test;
            proxy_ssl_verify off;
            proxy_pass https://persistent;
        }
        location /other_session {
            proxy_ssl_name other.test;
            proxy_ssl_verify off;
            proxy_ssl_session_reuse on;
            proxy_pass https://resumed;
        }
        location /session {
            proxy_ssl_session_reuse on;
            proxy_pass https://resumed;
        }
        location /no_sni_session {
            proxy_ssl_server_name off;
            proxy_ssl_session_reuse on;
            proxy_pass https://resumed;
        }
        location /grpc { grpc_pass grpcs://127.0.0.1:9443; }
        location /unavailable { proxy_pass https://unavailable; }
        location /retry {
            proxy_next_upstream error http_503;
            proxy_next_upstream_tries 2;
            proxy_pass https://retry;
        }
        location /badname {
            proxy_ssl_name mismatch.test;
            proxy_pass https://127.0.0.1:8443;
        }
        location /badchain {
            proxy_ssl_trusted_certificate other.pem;
            proxy_pass https://127.0.0.1:8443;
        }
        location /redirect {
            proxy_intercept_errors on;
            error_page 404 = /redirected;
            proxy_pass https://127.0.0.1:8443;
        }
        location /redirect_plain {
            proxy_intercept_errors on;
            error_page 404 = /redirected_plain;
            proxy_pass https://127.0.0.1:8443;
        }
        location /redirected_plain { proxy_pass http://127.0.0.1:8081; }
        location /redirected { return 200 redirected; }
        location /plain_keep { proxy_pass http://cleartext; }
        location /plain { proxy_pass http://127.0.0.1:8081; }
        location /direct { return 200 ok; }
    }
    server {
        listen 127.0.0.1:8081;
        access_log off;
        add_header X-Requests $connection_requests;
        add_header X-Name $ssl_server_name;
        return 200 ok;
    }
    server {
        listen 127.0.0.1:8443 ssl;
        access_log off;
        add_header X-Requests $connection_requests;
        add_header X-Name $ssl_server_name;
        location /retry { return 503; }
        location /redirect { return 404; }
        location / { return 200 ok; }
    }
    server {
        listen 127.0.0.1:9443 ssl;
        http2 on;
        access_log off;
        return 200 ok;
    }
}
EOF
$config =~ s/FIELDS/join('|', map { '$' . $_ } @fields)/e;
my $pool = $dynamic ? 'proxy_dynamic_keepalive 2;' : '';
my $location = $dynamic
    ? 'location = /dynamic { proxy_pass https://127.0.0.1:%%PORT_8443%%$uri; }'
    : '';
$config =~ s/%%DYNAMIC_POOL%%/$pool/;
$config =~ s/%%DYNAMIC_LOCATION%%/$location/;
$t->write_file_expand('nginx.conf', $config);
$t->write_file('openssl.conf', "[req]\ndistinguished_name = dn\n[dn]\n");
for my $name (qw/cert other/) {
    system('openssl req -x509 -newkey rsa:2048 -nodes -days 2 '
        . "-config $d/openssl.conf -subj /CN=origin.test -out $d/$name.pem "
        . "-keyout $d/key.pem >>$d/openssl.out 2>&1") == 0 or die "openssl: $?";
    if ($name eq 'cert') {
        $t->write_file('saved-key.pem', $t->read_file('key.pem'));
    }
}
$t->write_file('key.pem', $t->read_file('saved-key.pem'));
$t->run();
for my $path (qw/tls off no_sni keep1 keep2 other_keep session1 session2 other_session no_sni_session plain plain_keep1 plain_keep2 redirect redirect_plain direct/) {
    my $response = http_get('/' . $path);
    like($response, qr/200 OK/, "$path response");
    if ($path eq 'tls') {
        like($response, qr/^X-SNI: origin\.test\r?$/mi, 'repeated live SNI read');
        like($response, qr/X-TLS: origin.test\|TLSv1.2/i,
            'live values survive an earlier pre-upstream variable read');
    }
}
for my $path (qw/retry badname badchain unavailable/) {
    like(http_get('/' . $path), qr/502 Bad Gateway/, "$path response");
}
if ($dynamic) {
    my $response = http_get('/dynamic');
    like($response, qr/^X-TLS: origin\.test\|TLSv1\.2\r?$/mi,
        'dynamic upstream reports the negotiated TLS name and protocol');
    like($response, qr/^X-Name: origin\.test\r?$/mi,
        'the origin receives the reported SNI');
}
http_get('/grpc');
$t->stop();
my %records;
for my $line (split /\n/, $t->read_file('tls.log')) {
    my ($path, @values) = split /\|/, $line;
    my %row;
    @row{@fields, 'tries', 'requests', 'connection_reused', 'sni_received'} = @values;
    $records{$path} = \%row;
}
for my $path (qw/tls keep1 keep2 other_keep session1 session2 grpc redirected/) {
    my $row = $records{'/' . $path};
    is($row->{upstream_ssl_server_name}, 'origin.test', "$path actual SNI");
    is($row->{upstream_ssl_protocol}, 'TLSv1.2', "$path protocol");
    is($row->{upstream_ssl_verify}, 'SUCCESS', "$path validation");
    like($row->{upstream_ssl_cipher}, qr/^[A-Z0-9_-]+$/, "$path cipher");
}
is($records{'/off'}{upstream_ssl_verify}, 'NONE', 'verification disabled');
is($records{'/no_sni'}{upstream_ssl_server_name}, '-',
    'verification name is not reported as SNI when SNI is disabled');
is($records{'/no_sni'}{upstream_ssl_verify}, 'SUCCESS', 'verification without SNI');
is($records{'/keep1'}{requests}, '1', 'first request opens upstream connection');
is($records{'/keep2'}{requests}, '2', 'second request reuses upstream connection');
is($records{'/keep2'}{upstream_ssl_session_reused}, '.',
    'keepalive reuse is not TLS session resumption');
is($records{'/session1'}{upstream_ssl_session_reused}, '.', 'first full handshake');
is($records{'/session2'}{upstream_ssl_session_reused}, 'r', 'second resumed handshake');
is($records{'/badname'}{upstream_ssl_verify}, 'FAILED:hostname mismatch',
    'hostname validation error is retained');
like($records{'/badchain'}{upstream_ssl_verify}, qr/^FAILED:/,
    'certificate chain validation error is retained');
for my $path (qw/plain direct retry redirected_plain/) {
    for my $field (@fields) {
        is($records{'/' . $path}{$field}, '-', "$path no stale $field");
    }
}
is($records{'/retry'}{tries}, '2', 'TLS response followed by failed retry');
is($records{'/plain_keep1'}{connection_reused}, '.', 'first plain connection');
is($records{'/plain_keep2'}{connection_reused}, 'r', 'cached plain connection');
is($records{'/keep1'}{connection_reused}, '.', 'first TLS connection');
is($records{'/keep2'}{connection_reused}, 'r', 'cached TLS connection');
is($records{'/session2'}{connection_reused}, '.',
    'resumed TLS session uses a new connection');
is($records{'/direct'}{connection_reused}, '-', 'local return has no upstream');
is($records{'/retry'}{connection_reused}, '.', 'failed final attempt opened a new socket');
is($records{'/unavailable'}{connection_reused}, '-', 'no peer was selected');
is($records{'/no_sni_session'}{upstream_ssl_server_name}, '-',
    'a saved TLS session cannot supply a name that was not sent');
is($records{'/no_sni_session'}{upstream_ssl_session_reused}, 'r',
    'no-SNI case reuses a saved TLS session');
is($records{'/other_session'}{upstream_ssl_server_name}, 'other.test',
    'a new handshake preserves the newly sent SNI when resuming a session');
is($records{'/other_session'}{upstream_ssl_session_reused}, 'r',
    'a changed SNI reuses the saved session');
is($records{'/other_keep'}{connection_reused}, 'r',
    'a cached connection retains its actual original SNI');
