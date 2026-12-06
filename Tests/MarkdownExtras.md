# Markdown & Extras

[Jump](#markdown--extras)

---

***

___

##### Level five
###### Level six

1. Parent
   - Child
     - Grandchild
2. Next

> Quote
>
> > Nested quote

> [!NOTE]
> One alert.

!!! warning "Custom title"
    Admonition body.

[Titled](https://example.com "A title") <https://example.com> <mail@example.com> [Reference][ref]

[ref]: https://example.com "Reference title"

![Dot](dot.png "Image title")

| Left | Center | Right |
| :--- | :---: | ---: |
| ~~Strike~~ | H~2~O | E=mc^2^ |

- [ ] Task
  - [x] Child task

==Mark== <mark>HTML mark</mark> <kbd>Ctrl</kbd> :rocket: \*Escaped\*.[^note]

[^note]: First paragraph.

    Second paragraph.

Term
: Definition
: Another definition

<div align="center">
  <strong>Centered</strong><br>
  <em>HTML</em>
</div>

<details>
<summary>Open me</summary>

Inside details.

</details>

    literal code

Inline $E=mc^2$.

$$
\int_a^b f(x)\,dx
$$

```javascript
const marker = '--- ~~literal~~';
```

<script>document.body.dataset.untrusted='ran'</script>
