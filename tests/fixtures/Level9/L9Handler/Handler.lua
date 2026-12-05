xpcall(function() error("boom-handler-fx", 0) end, geterrorhandler())
