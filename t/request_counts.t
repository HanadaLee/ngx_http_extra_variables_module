#!/usr/bin/perl

# Internal redirects and subrequest nesting depth.

use warnings;
use strict;
use Test::More;

BEGIN { use FindBin; chdir($FindBin::Bin); }
use Test::Nginx;

my $t = Test::Nginx->new()->has(qw/http rewrite ssi ngx_http_extra_variables_module/)
    ->plan(4);

$t->write_file_expand('nginx.conf', <<'EOF');
%%TEST_GLOBALS%%
daemon off;
events { }
http {
    %%TEST_GLOBALS_HTTP%%
    server {
        listen 127.0.0.1:8080;
        server_name localhost;
        root %%TESTDIR%%;
        default_type text/html;
        ssi on;

        location = /once { rewrite ^ /counts last; }
        location = /twice { rewrite ^ /once last; }
        location = /counts { return 200 "$redirects:$subrequests"; }
    }
}
EOF

$t->write_file('tree.html', 'main=<!--#echo var="subrequests" -->;'
    . '<!--#include virtual="/branch.html" -->;sibling=<!--#include virtual="/counts" -->;'
    . 'main=<!--#echo var="subrequests" -->');
$t->write_file('branch.html', 'branch=<!--#echo var="subrequests" -->;'
    . 'leaf=<!--#include virtual="/twice" -->');
$t->run();

like(http_get('/counts'), qr/\r\n\r\n0:0\z/, 'initial main request');
like(http_get('/once'), qr/\r\n\r\n1:0\z/, 'one internal redirect');
like(http_get('/twice'), qr/\r\n\r\n2:0\z/, 'two internal redirects');
like(http_get('/tree.html'), qr/\r\n\r\nmain=0;branch=1;leaf=2:2;sibling=0:1;main=0\z/,
    'internal redirects stay local and sibling subrequests have the same depth');
