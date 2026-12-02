
aws s3 sync ./site/ s3://tanjp-static-sites-265307160366/patternvault/ --delete --profile tanjp-static
aws cloudfront create-invalidation --distribution-id E1SNLP2ZIR6G5G --paths "/*" --profile tanjp-static
