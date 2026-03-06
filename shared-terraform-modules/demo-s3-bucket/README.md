### demo-s3-bucket

最小可运行示例模块：创建一个 S3 bucket 并输出 `bucket_id` / `bucket_arn`。

#### Inputs

- `bucket_name` (string, required): 全局唯一的 bucket 名
- `tags` (map(string), optional): 资源标签

#### Outputs

- `bucket_id`
- `bucket_arn`

