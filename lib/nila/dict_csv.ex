# Defines Olam.DictCSV at compile time.
#
# priv/csv/enml is tab separated with quote escaping. This has to be a
# module-level call: NimbleCSV.define/2 defines a module, so calling it inside a
# function body would redefine that module on every invocation.
NimbleCSV.define(Olam.DictCSV, separator: "\t", escape: "\"")
