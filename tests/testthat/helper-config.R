# Function names called by generated code.
called_functions <- function(code) {
  pd <- utils::getParseData(parse(text = code, keep.source = TRUE))
  calls <- pd[pd$token == "SYMBOL_FUNCTION_CALL", ]
  pkgs <- pd[pd$token == "SYMBOL_PACKAGE", c("parent", "text")]
  calls$pkg <- pkgs$text[match(calls$parent, pkgs$parent)]
  unique(paste0(ifelse(is.na(calls$pkg), "", paste0(calls$pkg, "::")), calls$text))
}
