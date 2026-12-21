## Run from Vivado Tcl with: source /path/to/vivado/create_project.tcl
## Optional: set ZEDBOARD_BOARD_REPO to the directory containing Avnet board files.
set root [file normalize [file join [file dirname [info script]] ..]]
if {[info exists ::env(ZEDBOARD_BOARD_REPO)]} {
    set_param board.repoPaths [list [file normalize $::env(ZEDBOARD_BOARD_REPO)]]
}
if {[llength [get_board_parts -quiet avnet.com:zedboard:part0:1.4]] == 0} {
    error "Install Avnet ZedBoard board files 1.4 or set ZEDBOARD_BOARD_REPO before launching Vivado."
}
set build [file join $root build vivado]
create_project zed_systolic $build -part xc7z020clg484-1
set_property board_part avnet.com:zedboard:part0:1.4 [current_project]
add_files [glob -directory [file join $root rtl] *.v]
update_compile_order -fileset sources_1
source [file join $root vivado design_1.tcl]
set wrapper [make_wrapper -files [get_files */design_1.bd] -top]
add_files -norecurse $wrapper
set_property top design_1_wrapper [current_fileset]
update_compile_order -fileset sources_1
puts "Project created in $build. Validate the block design, then generate the bitstream."
