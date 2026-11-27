// The same configuration is copied into every lume repo (doc-7, Commits).
export default {
  defaultIgnores: false,
  parserPreset: {
    parserOpts: {
      headerPattern: /^(LUME-\d+): (\S.*)$/,
      headerCorrespondence: ['type', 'subject'],
    },
  },
  rules: {
    'type-empty': [2, 'never'],
    'subject-empty': [2, 'never'],
    'header-max-length': [2, 'always', 72],
    'body-empty': [2, 'always'],
    'footer-empty': [2, 'always'],
  },
};
