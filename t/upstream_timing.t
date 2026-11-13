#!/usr/bin/perl

# Upstream timing supplied by the independent core patch.

use warnings;
use strict;
use Test::More;

BEGIN { use FindBin; chdir($FindBin::Bin); }
use Test::Nginx;

plan(skip_all => 'requires upstream timing core patch')
	if defined $ENV{TEST_NGINX_UPSTREAM_TIMING}
		&& !$ENV{TEST_NGINX_UPSTREAM_TIMING};

my $t = Test::Nginx->new()->has(qw/http http_ssl http_v2 proxy rewrite
	socket_ssl ngx_http_extra_variables_module/)->has_daemon('openssl');
my @times = qw/start_msec ssl_start_msec send_start_msec send_end_msec
	header_msec end_msec/;
my @durations = qw/transport_connect_time ssl_time send_time read_time/;
my @fields = map { ($_, 'last_' . $_) } (@times, @durations);
my @success = qw/plain tls keep1 keep2 unbuffered h2/;
$t->plan(27 * @success + 2 + 14 + 13 + 21);
my $d = $t->testdir();
my $config = <<'EOF';
%%TEST_GLOBALS%%
daemon off;
events {}
http {
    %%TEST_GLOBALS_HTTP%%
    log_format timing '$uri|FIELDS|$upstream_tries|$upstream_http_x_requests';
    ssl_certificate cert.pem;
    ssl_certificate_key key.pem;
    upstream persistent {
        server 127.0.0.1:8443;
        keepalive 1;
    }
    upstream retry {
        server 127.0.0.1:8999 max_fails=0;
        server 127.0.0.1:8081 backup;
    }
    server {
        listen 127.0.0.1:8080;
        access_log %%TESTDIR%%/timing.log timing;
        proxy_http_version 1.1;
        proxy_set_header Connection "";
        location /plain { proxy_pass http://127.0.0.1:8081; }
        location /tls { proxy_pass https://127.0.0.1:8443; }
        location /keep { proxy_pass https://persistent; }
        location /unbuffered {
            proxy_request_buffering off;
            proxy_buffering off;
            proxy_pass http://127.0.0.1:8081;
        }
        location /h2 {
            proxy_http_version 2;
            proxy_pass https://127.0.0.1:8443;
        }
        location /retry {
            proxy_next_upstream_tries 2;
            proxy_pass http://retry;
        }
        location /failed { proxy_pass http://127.0.0.1:8999; }
        location /direct { return 200 ok; }
    }
    server {
        listen 127.0.0.1:8081;
        access_log off;
        return 200 ok;
    }
    server {
        listen 127.0.0.1:8443 ssl;
        http2 on;
        access_log off;
        add_header X-Requests $connection_requests;
        return 200 ok;
    }
}
EOF
$config =~ s/FIELDS/join('|', map { '$upstream_' . $_ } @fields)/e;
$t->write_file_expand('nginx.conf', $config);
$t->write_file('openssl.conf', "[req]\ndistinguished_name = dn\n[dn]\n");
system('openssl req -x509 -newkey rsa:2048 -nodes -days 2 '
	. "-config $d/openssl.conf -subj /CN=timing.test -out $d/cert.pem "
	. "-keyout $d/key.pem >>$d/openssl.out 2>&1") == 0 or die "openssl: $?";
$t->run();

for my $path (@success) {
	my $response = $path eq 'unbuffered'
		? http("POST /$path HTTP/1.0\r\nHost: localhost\r\n"
			. "Content-Length: 4\r\n\r\ndata")
		: http_get('/' . $path);
	like($response, qr/200 OK/, "$path response");
}
like(http_get('/retry'), qr/200 OK/, 'retry reaches backup');
like(http_get('/failed'), qr/502 Bad Gateway/, 'connection failure');
like(http_get('/direct'), qr/200 OK/, 'direct response');
$t->stop();

my %records;
for my $line (split /\n/, $t->read_file('timing.log')) {
	my ($path, @values) = split /\|/, $line;
	my %row;
	@row{@fields, 'tries', 'requests'} = @values;
	$records{$path} = \%row;
}

for my $path (@success) {
	my $row = $records{'/' . $path};
	for my $field (qw/start_msec send_start_msec send_end_msec header_msec end_msec/) {
		like($row->{$field}, qr/^\d+\.\d{3}$/, "$path $field");
		is($row->{'last_' . $field}, $row->{$field}, "$path last $field");
	}
	my $tls = $path =~ /^(?:tls|keep1|h2)$/;
	like($row->{ssl_start_msec}, $tls ? qr/^\d+\.\d{3}$/ : qr/^-$/,
		"$path SSL start");
	is($row->{last_ssl_start_msec}, $row->{ssl_start_msec}, "$path last SSL start");
	for my $field (@durations) {
		like($row->{$field}, qr/^(?:-|\d+\.\d{3})$/, "$path $field");
		is($row->{'last_' . $field}, $row->{$field}, "$path last $field");
	}
	my @ordered = map { $row->{$_} }
		qw/start_msec send_start_msec send_end_msec header_msec end_msec/;
	for my $i (1 .. $#ordered) {
		cmp_ok($ordered[$i], '>=', $ordered[$i - 1], "$path timestamp order $i");
	}
	SKIP: {
		skip 'no TLS handshake on this upstream attempt', 2 unless $tls;
		cmp_ok($row->{ssl_start_msec}, '>=', $row->{start_msec}, "$path SSL after start");
		cmp_ok($row->{ssl_start_msec}, '<=', $row->{send_start_msec}, "$path SSL before send");
	}
}
is($records{'/keep1'}{requests}, '1', 'first request opens upstream TLS connection');
is($records{'/keep2'}{requests}, '2', 'second request reuses upstream TLS connection');

my $retry = $records{'/retry'};
for my $field (@times) {
	my $pattern = $field =~ /^(?:start|end)_msec$/
		? qr/^\d+\.\d{3}, \d+\.\d{3}$/
		: $field eq 'ssl_start_msec' ? qr/^-, -$/ : qr/^-, \d+\.\d{3}$/;
	like($retry->{$field}, $pattern, "retry $field records both attempts");
	my @attempts = split /, /, $retry->{$field};
	is($retry->{'last_' . $field}, $attempts[-1], "retry last $field");
}
is($retry->{tries}, '2', 'retry attempt count');

my $failed = $records{'/failed'};
for my $field (@times) {
	like($failed->{$field}, $field =~ /^(?:start|end)_msec$/
		? qr/^\d+\.\d{3}$/ : qr/^-$/, "failed $field");
	is($failed->{'last_' . $field}, $failed->{$field}, "failed last $field");
}
for my $field (@fields) {
	is($records{'/direct'}{$field}, '-', "no upstream $field");
}
