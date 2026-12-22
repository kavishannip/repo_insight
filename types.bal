
type PineconeDocumentMatch record {
    string _id;
    float _score?;
    string text?;
    string 'source?;
};

type PineconeDocumentSearchResponse record {
    PineconeDocumentMatch[] matches?;
};

type PineconeDocumentRef record {
    string _id;
};

type PineconePagination record {
    string next?;
};

type PineconeDocumentListResponse record {
    PineconeDocumentRef[] documents?;
    PineconePagination pagination?;
};
