# Hosts MediaRemoteBridge inside Apple's perl. Usage: perl nowplaying.pl <dylib> <anotch_stream|anotch_command>
use strict;
use DynaLoader;
$| = 1;
my ($lib, $fn) = @ARGV;
my $handle = DynaLoader::dl_load_file($lib, 0) or die "cannot load $lib\n";
my $symbol = DynaLoader::dl_find_symbol($handle, $fn) or die "missing $fn\n";
DynaLoader::dl_install_xsub("main::run", $symbol);
run();
