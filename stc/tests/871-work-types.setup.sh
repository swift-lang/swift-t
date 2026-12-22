# Work type t0 is assigned no workers on purpose: this test checks
# that Turbine reports that cleanly (issue #133).  Do not set
# TURBINE_T0_WORKERS here.  (The lower case name that was set here
# before is not read by Turbine, so it had no effect.)
export PROCS=4

# We request more ranks than a small CI runner has cores.  Open MPI
# refuses to oversubscribe by default ("not enough slots available");
# allow it.  These are Open MPI variables, ignored by other MPIs.
export OMPI_MCA_rmaps_base_oversubscribe=yes                  # Open MPI 4
export PRTE_MCA_rmaps_default_mapping_policy=:oversubscribe   # Open MPI 5
