#!/usr/bin/perl

# Subrequests share indexed variables, but must retain their own TLS results.

use warnings;
use strict;
use Test::More;

BEGIN { use FindBin; chdir($FindBin::Bin); }
use Test::Nginx;

plan(skip_all => 'requires upstream SSL variables core patch')
    if defined $ENV{TEST_NGINX_UPSTREAM_SSL_VARIABLES}
        && !$ENV{TEST_NGINX_UPSTREAM_SSL_VARIABLES};

my $t = Test::Nginx->new()->has(qw/http http_ssl proxy rewrite ssi
    socket_ssl ngx_http_extra_variables_module/)->has_daemon('openssl')->plan(7);
my $d = $t->testdir();

my $config = <<'EOF';
%%TEST_GLOBALS%%
daemon off;
events {}
http {
    %%TEST_GLOBALS_HTTP%%
    variables_hash_max_size 2048;
    variables_hash_bucket_size 128;
    log_format tls '$uri|$status';
    ssl_certificate cert.pem;
    ssl_certificate_key key.pem;
    ssl_protocols TLSv1.2;
    server {
        listen 127.0.0.1:8080;
        log_subrequest on;
        access_log %%TESTDIR%%/tls.log tls;
        ssi on;
        proxy_ssl_server_name on;
        proxy_ssl_session_reuse off;
        proxy_ssl_protocols TLSv1.2;
        location /parent {
            proxy_ssl_name parent.test;
            proxy_pass https://127.0.0.1:8443;
        }
        location /one {
            proxy_ssl_name one.test;
            proxy_intercept_errors on;
            error_page 404 = /done_one;
            proxy_pass https://127.0.0.1:8444;
        }
        location /two {
            proxy_ssl_name two.test;
            proxy_intercept_errors on;
            error_page 404 = /done_two;
            proxy_pass https://127.0.0.1:8445;
        }
        location /done_one {
            default_type text/html;
            return 200 'one:TLS_FIELDS;';
        }
        location /done_two {
            default_type text/html;
            return 200 'two:TLS_FIELDS;';
        }
    }
    server {
        listen 127.0.0.1:8443 ssl;
        listen 127.0.0.1:8444 ssl;
        listen 127.0.0.1:8445 ssl;
        access_log off;
        default_type text/html;
        location /parent {
            return 200 '<!--#include virtual="/one" wait="yes" --><!--#include virtual="/two" wait="yes" -->parent:TLS_FIELDS;';
        }
        location / { return 404; }
    }
}
EOF
my $fields = join '|', map { qq{<!--#echo var="upstream_ssl_$_" -->} }
    qw/server_name session_reused protocol verify cipher/;
$config =~ s/TLS_FIELDS/$fields/g;
$t->write_file_expand('nginx.conf', $config);

$t->write_file('openssl.conf', "[req]\ndistinguished_name = dn\n[dn]\n");
system('openssl req -x509 -newkey rsa:2048 -nodes -days 2 '
    . "-config $d/openssl.conf -subj /CN=origin.test -out $d/cert.pem "
    . "-keyout $d/key.pem >>$d/openssl.out 2>&1") == 0 or die "openssl: $?";

$t->run();
my $response = http_get('/parent');
like($response, qr/200 OK/, 'parent response');
for my $name (qw/one two parent/) {
    like($response, qr/\Q$name:$name.test|.|TLSv1.2|NONE|\E[A-Z0-9_-]+;/,
        "$name reads all five unindexed TLS values after peer release");
}
$t->stop();

my %records;
for my $line (split /\n/, $t->read_file('tls.log')) {
    my ($uri, $status) = split /\|/, $line;
    $records{$uri} = $status;
}
for my $name (qw/one two parent/) {
    my $uri = $name eq 'parent' ? '/parent' : '/done_' . $name;
    is($records{$uri}, 200, "$name completed in its own request context");
}
