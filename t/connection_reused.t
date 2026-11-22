#!/usr/bin/perl

# Tests for downstream connection reuse.

use warnings;
use strict;

use Test::More;
use lib 'lib';
use Test::Nginx;
use Test::Nginx::HTTP2;

my $t = Test::Nginx->new()->has(qw/http http_v2 proxy rewrite/)->plan(4);

$t->write_file_expand('nginx.conf', <<'EOF');
%%TEST_GLOBALS%%

daemon off;

events {}

http {
    %%TEST_GLOBALS_HTTP%%

    server {
        listen 127.0.0.1:8080;
        http2 on;
        add_header X-Reused $connection_reused;
        location / { return 200 ok; }
        location /wait { proxy_pass http://127.0.0.1:8081; }
    }
    server {
        listen 127.0.0.1:8081;
        return 200 ok;
    }
}
EOF
$t->run();

my $request = "GET / HTTP/1.1\r\nHost: localhost\r\n";
my $response = http($request . "\r\n" . $request . "Connection: close\r\n\r\n");
is_deeply([ $response =~ /^X-Reused: ([.r])\r?$/gmi ], [ '.', 'r' ],
    'HTTP/1.1 requests on one connection');
like(http_get('/'), qr/^X-Reused: \.\r?$/mi, 'fresh client connection');

# Hold the first stream open until the second has finished.
my $s = Test::Nginx::HTTP2->new();
my $first = $s->new_stream({ method => 'POST', path => '/wait', body_more => 1 });
my $next = $s->new_stream({ path => '/' });
is(reused($s, $next), 'r', 'second HTTP/2 stream finishes first');
{
    local $s->{last_stream} = $first;
    $s->h2_body('x');
}
is(reused($s, $first), '.', 'first HTTP/2 stream retains its own ordinal');

sub reused {
    my ($s, $sid) = @_;
    my $frames = $s->read(all => [{ sid => $sid, fin => 1 }]);
    my ($h) = grep { $_->{type} eq 'HEADERS' && $_->{sid} == $sid } @$frames;
    return $h && $h->{headers}->{'x-reused'};
}
