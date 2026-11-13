#!/usr/bin/perl

# Request measurements supplied by the independent core patch.

use warnings;
use strict;
use Test::More;

BEGIN { use FindBin; chdir($FindBin::Bin); }
use Test::Nginx;

plan(skip_all => 'requires timing core patches') unless $ENV{TEST_NGINX_TIMING};

my $t = Test::Nginx->new()->has(qw/http http_ssl proxy rewrite socket_ssl
	ngx_http_extra_variables_module/)->has_daemon('openssl');
my $h2 = $t->has_module('http_v2') && $t->has_feature('socket_ssl_alpn');
require Test::Nginx::HTTP2 if $h2;
my @protocols = (1, $h2 ? 2 : ());
my @fields = qw/request_created_msec response_header_sent_msec
	request_header_length request_body_length request_handling_time
	response_body_time/;
$t->plan((@fields + 5) * @protocols);
my $d = $t->testdir();
my $config = <<'EOF';
%%TEST_GLOBALS%%
daemon off;
events {}
http {
    %%TEST_GLOBALS_HTTP%%
    log_format timing '$uri|FIELDS';
    ssl_certificate cert.pem;
    ssl_certificate_key key.pem;
    server {
        listen 127.0.0.1:8443 ssl;
        HTTP2
        access_log %%TESTDIR%%/timing.log timing;
        location / { proxy_pass https://127.0.0.1:8444; }
    }
    server {
        listen 127.0.0.1:8444 ssl;
        access_log off;
        return 200 ok;
    }
}
EOF
$config =~ s/FIELDS/join('|', map { '$' . $_ } @fields)/e;
$config =~ s/HTTP2/$h2 ? 'http2 on;' : ''/e;
$t->write_file_expand('nginx.conf', $config);
$t->write_file('openssl.conf', "[req]\ndistinguished_name = dn\n[dn]\n");
system('openssl req -x509 -newkey rsa:2048 -nodes -days 2 '
	. "-config $d/openssl.conf -subj /CN=timing.test -out $d/cert.pem "
	. "-keyout $d/key.pem >>$d/openssl.out 2>&1") == 0 or die "openssl: $?";
$t->run();

for my $protocol (@protocols) {
	if ($protocol == 1) {
		like(http_get('/h1', SSL => 1,
			PeerAddr => '127.0.0.1:' . port(8443)), qr/200 OK/,
			'HTTP/1 response');
	} else {
		my $socket = http('', start => 1, SSL => 1,
			PeerAddr => '127.0.0.1:' . port(8443),
			SSL_alpn_protocols => ['h2']);
		my $s = Test::Nginx::HTTP2->new(undef, socket => $socket);
		my $id = $s->new_stream({ path => '/h2' });
		my $frames = $s->read(all => [{ sid => $id, fin => 1 }]);
		my ($headers) = grep { $_->{type} eq 'HEADERS' } @$frames;
		is($headers->{headers}{':status'}, 200, 'HTTP/2 response');
	}
}
$t->stop();
my %rows = map { my ($uri, @values) = split /\|/; ($uri, \@values) }
	split /\n/, $t->read_file('timing.log');
for my $protocol (@protocols) {
	my $values = $rows{"/h$protocol"} || [];
	is(scalar @$values, scalar @fields, "HTTP/$protocol log fields");
	my %value;
	@value{@fields} = @$values;
	for my $name (@fields) {
		like($value{$name}, qr/^\d+(?:\.\d{3})?$/,
			"HTTP/$protocol $name");
	}
	cmp_ok($value{response_header_sent_msec}, '>=',
		$value{request_created_msec}, 'response follows request');
	cmp_ok($value{request_header_length}, '>', 0, 'request headers counted');
	is($value{request_body_length}, 0, 'bodyless request');
}
