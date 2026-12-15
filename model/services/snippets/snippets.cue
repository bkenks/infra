package snippets

_AssignIDs: [_]~(ID,_): {_ID: ID}

fnox: {
	InfraProvider: {
		providers: _AssignIDs & {
			onepassword: {
				account: "FUKUXFLIDREQDELXYP2PALUAVY"
				type:    "1password"
				vault:   "infra"
			}
		}
	}
}
