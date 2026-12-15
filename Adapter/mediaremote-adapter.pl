#!/usr/bin/perl
# Charge MediaRemoteAdapter.dylib dans perl (binaire Apple) et lance la boucle d'événements.
use strict;
use warnings;
use DynaLoader;

my $library = shift @ARGV or die "usage: mediaremote-adapter.pl <MediaRemoteAdapter.dylib>\n";
my $handle = DynaLoader::dl_load_file($library, 0) or die DynaLoader::dl_error() . "\n";
my $symbol = DynaLoader::dl_find_symbol($handle, "adapter_run") or die DynaLoader::dl_error() . "\n";
DynaLoader::dl_install_xsub("main::adapter_run", $symbol);
adapter_run();
