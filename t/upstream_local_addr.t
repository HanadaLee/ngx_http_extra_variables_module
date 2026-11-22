#!/usr/bin/perl

# Compare each local endpoint with the peer observed by the origin.

use warnings;
use strict;
use Test::More;
use Socket qw/AF_INET6 SOCK_STREAM inet_pton pack_sockaddr_in6/;

BEGIN { use FindBin; chdir($FindBin::Bin); }
use Test::Nginx;

plan(skip_all => 'requires upstream state patch')
    if defined $ENV{TEST_NGINX_UPSTREAM_TIMING} && !$ENV{TEST_NGINX_UPSTREAM_TIMING};

my $t = Test::Nginx->new()->has(qw/http proxy rewrite upstream_keepalive
    ngx_http_extra_variables_module/)->plan(14);
my $sock;
my $ipv6 = socket($sock, AF_INET6, SOCK_STREAM, 0)
    && bind($sock, pack_sockaddr_in6(0, inet_pton(AF_INET6, '::1')));
close $sock if $ipv6;
my $config = <<'EOF';
%%TEST_GLOBALS%%
daemon off;
events {}
http {
    %%TEST_GLOBALS_HTTP%%
    log_format local '$uri|$upstream_local_addr|$upstream_last_local_addr';
    log_format peer '$uri|$remote_addr:$remote_port';
    IPV6_ORIGIN
    upstream pool {
        server 127.0.0.1:8081;
        keepalive 2;
    }
    upstream retry {
        server 127.0.0.1:8082;
        server 127.0.0.1:8081 backup;
    }
    server {
        listen 127.0.0.1:8080;
        access_log %%TESTDIR%%/local.log local;
        UPSTREAM_LOG
        proxy_bind 127.0.0.1;
        proxy_http_version 1.1;
        proxy_set_header Connection "";
        IPV6_PROXY
        location /ok { proxy_pass http://pool; }
        location /retry {
            proxy_next_upstream http_502;
            proxy_pass http://retry;
        }
        location /redirect {
            proxy_intercept_errors on;
            error_page 502 = @backend;
            proxy_pass http://127.0.0.1:8082;
        }
        location @backend { proxy_pass http://127.0.0.1:8081; }
        location /lastunix {
            proxy_intercept_errors on;
            error_page 502 = @unix;
            proxy_pass http://127.0.0.1:8082;
        }
        location @unix { proxy_pass http://unix:%%TESTDIR%%/origin.sock; }
        location /unix {
            proxy_pass http://unix:%%TESTDIR%%/origin.sock;
        }
        location /none { return 200 local; }
    }
    server {
        listen 127.0.0.1:8081;
        listen unix:%%TESTDIR%%/origin.sock;
        access_log %%TESTDIR%%/good.log peer;
        return 200 good;
    }
    server {
        listen 127.0.0.1:8082;
        access_log %%TESTDIR%%/bad.log peer;
        return 502;
    }
}
EOF
my $origin = $ipv6 ? 'server { listen [::1]:%%PORT_8446%%; return 200 "[$remote_addr]:$remote_port"; }' : '';
my $proxy = $ipv6 ? 'location /v6 { proxy_bind off; proxy_pass http://[::1]:%%PORT_8446%%; }' : '';
my $upstream_log = $t->has_module('ngx_http_upstream_log_module');
my $attempts = $upstream_log ? 'upstream_log %%TESTDIR%%/attempts.log local;' : '';
$config =~ s/UPSTREAM_LOG/$attempts/;
$config =~ s/IPV6_ORIGIN/$origin/;
$config =~ s/IPV6_PROXY/$proxy/;
$t->write_file_expand('nginx.conf', $config);
$t->run();
http_get($_) for qw(/ok /ok /retry /redirect /none /unix /lastunix);
my $v6 = http_get('/v6') if $ipv6;
$t->stop();

my $logs = $t->read_file('local.log');
my $good = $t->read_file('good.log');
my $bad = $t->read_file('bad.log');
my $addr = qr/127\.0\.0\.1:[1-9]\d*/;
my @ok = $good =~ m{^/ok\|($addr)$}mg;
is(scalar @ok, 2, 'origin received both keepalive requests');
is($ok[0], $ok[1], 'both requests arrived on the same origin connection');
is_deeply([ $logs =~ m{^/ok\|([^\n]+)$}mg ],
    [ map { "$_|$_" } @ok ], 'source IP and port match both origin requests');
for my $case ([retry => ', '], [redirect => ' : ']) {
    my ($uri, $separator) = @$case;
    my ($first) = $bad =~ m{^/$uri\|($addr)$}m;
    my ($last) = $good =~ m{^/$uri\|($addr)$}m;
    ok(defined $first && defined $last, "$uri reaches both origin sockets");
    my ($entry) = $logs =~ m{^/$uri\|([^\n]+)$}m;
    is($entry, "$first$separator$last|$last", "$uri order and last endpoint");
}
like($logs, qr{^/none\|-\|-$}m, 'no upstream');
like($logs, qr{^/unix\|-\|-$}m, 'UNIX socket has no IP endpoint');
my ($initial) = $bad =~ m{^/lastunix\|($addr)$}m;
ok(defined $initial, 'first group connected over TCP');
like($logs, qr{^/lastunix\|\Q$initial\E : -\|-$}m, 'no fallback to an older IP');
SKIP: {
    skip 'IPv6 loopback unavailable', 2 unless $ipv6;
    my ($peer) = $v6 =~ /(\[::1\]:[1-9]\d*)$/;
    ok(defined $peer, 'IPv6 origin returned its peer');
    like($logs, qr{^/v6\|\Q$peer\E\|\Q$peer\E$}m, 'IPv6 uses [address]:port');
}
SKIP: {
    skip 'upstream_log module unavailable', 1 unless $upstream_log;
    my $attempt_log = $t->read_file('attempts.log');
    my ($first) = $bad =~ m{^/retry\|($addr)$}m;
    my ($last) = $good =~ m{^/retry\|($addr)$}m;
    is_deeply([ $attempt_log =~ m{^/retry\|([^\n]+)$}mg ],
        [ "$first|$first", "$first, $last|$last" ], 'one upstream log per attempt');
}
