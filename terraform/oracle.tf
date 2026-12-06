provider "oci" {
  tenancy_ocid = "ocid1.tenancy.oc1..aaaaaaaaybgz52l6znsorkdflr7xa22d3vnkvpal26bbctgutivnr2r7rfla"
  user_ocid    = "ocid1.user.oc1..aaaaaaaakvzhczzafpym2s2arxgyc43t45qjapux76m274rvybylvhaygi5q"
  fingerprint  = "8c:d8:78:e2:77:8e:be:59:91:7a:85:5b:3a:ce:7c:1e"
  private_key  = var.oci_private_key
  region       = "eu-frankfurt-1"
}
